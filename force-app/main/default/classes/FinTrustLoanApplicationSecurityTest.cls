@IsTest
private with sharing class FinTrustLoanApplicationSecurityTest {
    private class Fixture {
        Id accountId;
        Id loanId;
        Id documentId;
    }

    private static User makeUser(String suffix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1];
        String stamp = String.valueOf(DateTime.now().getTime());
        User u = new User(
            Alias = ('ft' + suffix).left(8),
            Email = 'ftsignoff.' + suffix + '@example.invalid',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Fictional Security ' + suffix,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            ProfileId = p.Id,
            Username = 'ftsignoff.' + UserInfo.getOrganizationId().left(15) + '.' + suffix + '.' + stamp + '@example.invalid',
            CommunityNickname = 'ftsgn' + suffix + stamp
        );
        // Test-only setup DML. No permanent user or license allocation survives.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system u;
        }
        return u;
    }

    private static void grantReadOnly(User u, String suffix, Boolean includeDocumentCount) {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PermissionSet ps = new PermissionSet(
                Name = 'FTSignoff_' + suffix,
                Label = 'Fictional Signoff ' + suffix
            );
            insert as system ps;
            List<ObjectPermissions> objects = new List<ObjectPermissions>();
            for (String objectName : new List<String>{'Account', 'Opportunity', 'Loan_Applications__c', 'Loan_Document__c'}) {
                objects.add(new ObjectPermissions(
                    ParentId = ps.Id, SobjectType = objectName,
                    PermissionsRead = true, PermissionsCreate = false,
                    PermissionsEdit = false, PermissionsDelete = false,
                    PermissionsViewAllRecords = false, PermissionsModifyAllRecords = false
                ));
            }
            insert as system objects;
            List<FieldPermissions> fields = new List<FieldPermissions>();
            for (String fieldName : new List<String>{
                'Customer__c', 'Opportunity__c', 'Requested_Amount__c', 'Loan_Status__c',
                'Document_Count__c', 'Verified_Document_Count__c', 'All_Documents_Verified__c'
            }) {
                if (!includeDocumentCount && fieldName == 'Document_Count__c') continue;
                fields.add(new FieldPermissions(
                    ParentId = ps.Id, SobjectType = 'Loan_Applications__c',
                    Field = 'Loan_Applications__c.' + fieldName,
                    PermissionsRead = true, PermissionsEdit = false
                ));
            }
            for (String fieldName : new List<String>{
                'Document_Type__c', 'Verified__c', 'Received_On__c', 'Document_Reference__c'
            }) {
                fields.add(new FieldPermissions(
                    ParentId = ps.Id, SobjectType = 'Loan_Document__c',
                    Field = 'Loan_Document__c.' + fieldName,
                    PermissionsRead = true, PermissionsEdit = false
                ));
            }
            insert as system fields;
            insert as system new PermissionSetAssignment(
                AssigneeId = u.Id, PermissionSetId = ps.Id
            );
        }
    }

    private static Fixture createFixture(Id ownerId) {
        // Explicit system mode is used only to prepare isolated fictional fixtures.
        Account a = new Account(Name = 'Fictional Signoff Security Household', OwnerId = ownerId);
        insert as system a;
        Loan_Applications__c loan = new Loan_Applications__c(
            Customer__c = a.Id, Requested_Amount__c = 100,
            Loan_Status__c = 'Draft', OwnerId = ownerId
        );
        insert as system loan;
        Loan_Document__c document = new Loan_Document__c(
            Loan_Application__c = loan.Id, Document_Type__c = 'Identity Proof',
            Verified__c = true, Document_Reference__c = 'FICTIONAL-SECURITY-ONLY'
        );
        insert as system document;
        Fixture f = new Fixture();
        f.accountId = a.Id; f.loanId = loan.Id; f.documentId = document.Id;
        return f;
    }

    @IsTest static void permittedUserReadsServiceFields() {
        User u = makeUser('allowed');
        grantReadOnly(u, 'Allowed', true);
        System.runAs(u) {
            System.assertEquals(true, Loan_Applications__c.SObjectType.getDescribe().isAccessible());
            System.assertEquals(false, Loan_Applications__c.SObjectType.getDescribe().isDeletable());
            System.assertEquals(true, Loan_Applications__c.Document_Count__c.getDescribe().isAccessible());
            System.assertEquals(true, Opportunity.SObjectType.getDescribe().isAccessible());
            System.assertEquals(true, Loan_Applications__c.Opportunity__c.getDescribe().isAccessible());
            Fixture f = createFixture(u.Id);
            Test.startTest();
            List<Loan_Applications__c> rows = FinTrustLoanApplicationService.forAccount(f.accountId);
            Test.stopTest();
            System.assertEquals(1, rows.size(), 'Read-only permitted user must get the fixture loan');
            System.assertEquals(f.loanId, rows[0].Id);
            System.assertEquals(100, rows[0].Requested_Amount__c);
            System.assertEquals(1, rows[0].Document_Count__c);
            System.assertEquals(1, rows[0].Loan_Documents__r.size());
            System.assertEquals(f.documentId, rows[0].Loan_Documents__r[0].Id);
            System.assertEquals(true, rows[0].Loan_Documents__r[0].Verified__c);
        }
    }

    @IsTest static void inaccessibleFieldIsExplicitlyDenied() {
        User u = makeUser('field');
        grantReadOnly(u, 'MissingField', false);
        System.runAs(u) {
            System.assertEquals(true, Loan_Applications__c.SObjectType.getDescribe().isAccessible());
            System.assertEquals(false, Loan_Applications__c.Document_Count__c.getDescribe().isAccessible(),
                'Precondition: Document_Count__c must be intentionally inaccessible');
            for (String fieldName : new List<String>{
                'Customer__c', 'Opportunity__c', 'Requested_Amount__c', 'Loan_Status__c',
                'Verified_Document_Count__c', 'All_Documents_Verified__c'
            }) {
                System.assertEquals(true, Schema.SObjectType.Loan_Applications__c.fields.getMap()
                    .get(fieldName).getDescribe().isAccessible(), 'Other selected field must be readable: ' + fieldName);
            }
            System.assertEquals(true, Loan_Document__c.SObjectType.getDescribe().isAccessible());
            System.assertEquals(true, Opportunity.SObjectType.getDescribe().isAccessible());
            Fixture f = createFixture(u.Id);
            Boolean directDenied = false;
            Boolean serviceDenied = false;
            Test.startTest();
            try {
                List<Loan_Applications__c> rows = [
                    SELECT Id, Document_Count__c FROM Loan_Applications__c
                    WHERE Id = :f.loanId WITH USER_MODE
                ];
            } catch (QueryException e) {
                directDenied = true;
                System.debug(LoggingLevel.ERROR, 'FTSEC|EXPECTED_FIELD_DENIAL|' + e.getMessage());
            }
            try {
                FinTrustLoanApplicationService.forAccount(f.accountId);
            } catch (QueryException e) {
                serviceDenied = true;
                System.debug(LoggingLevel.ERROR, 'FTSEC|EXPECTED_SERVICE_FIELD_DENIAL|' + e.getMessage());
            }
            Test.stopTest();
            System.assertEquals(true, directDenied, 'WITH USER_MODE must reject the inaccessible selected field');
            System.assertEquals(true, serviceDenied, 'The deployed service must reject the inaccessible selected field');
        }
    }

    @IsTest static void missingObjectAccessIsExplicitlyDenied() {
        User u = makeUser('object');
        Fixture f;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            f = createFixture(UserInfo.getUserId());
        }
        System.runAs(u) {
            System.assertEquals(false, Loan_Applications__c.SObjectType.getDescribe().isAccessible(),
                'Precondition: this test user must have no Loan Application object access');
            Boolean denied = false;
            Test.startTest();
            try {
                List<Loan_Applications__c> rows = [
                    SELECT Id FROM Loan_Applications__c
                    WHERE Id = :f.loanId WITH USER_MODE
                ];
            } catch (QueryException e) {
                denied = true;
                System.debug(LoggingLevel.ERROR, 'FTSEC|EXPECTED_OBJECT_DENIAL|' + e.getMessage());
            }
            Test.stopTest();
            System.assertEquals(true, denied, 'WITH USER_MODE must reject missing object access');
        }
    }
}