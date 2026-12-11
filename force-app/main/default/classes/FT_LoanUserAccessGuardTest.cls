@IsTest(SeeAllData=false)
private class FT_LoanUserAccessGuardTest {
    private static Loan_Applications__c fixture(Boolean includeDocuments) {
        Account account = new Account(Name='FT Module 4B fictional test household');
        insert as system account;
        Opportunity opportunity = new Opportunity(Name='FT Module 4B fictional opportunity',
            AccountId=account.Id, StageName='Qualification', CloseDate=Date.today().addDays(10));
        insert as system opportunity;
        Loan_Applications__c loan = new Loan_Applications__c(Customer__c=account.Id,
            Opportunity__c=opportunity.Id, Application_Date__c=Date.today(),
            Loan_Type__c='Personal Loan', Requested_Amount__c=1000, Loan_Status__c='Draft');
        insert as system loan;
        if (includeDocuments) {
            insert as system new List<Loan_Document__c>{
                new Loan_Document__c(Loan_Application__c=loan.Id, Document_Type__c='Identity Proof', Verified__c=true),
                new Loan_Document__c(Loan_Application__c=loan.Id, Document_Type__c='Income Proof', Verified__c=true),
                new Loan_Document__c(Loan_Application__c=loan.Id, Document_Type__c='Address Proof', Verified__c=true)
            };
        }
        return loan;
    }

    private static FT_LoanUserAccessGuard.Request request(Id loanId, String actionName) {
        FT_LoanUserAccessGuard.Request request = new FT_LoanUserAccessGuard.Request();
        request.recordId = loanId;
        request.actionName = actionName;
        return request;
    }

    private static User restrictedUser() {
        Profile profile = [SELECT Id FROM Profile
            WHERE UserLicense.Name = 'Salesforce' AND PermissionsModifyAllData = false
            ORDER BY Name LIMIT 1];
        String suffix = String.valueOf(DateTime.now().getTime());
        User user = new User(Username='ft.restricted.' + suffix + '@example.invalid',
            Email='ft.restricted.' + suffix + '@example.invalid', LastName='Restricted',
            Alias='ftrest', ProfileId=profile.Id, TimeZoneSidKey='America/Los_Angeles',
            LocaleSidKey='en_US', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US');
        insert user;
        return user;
    }

    @IsTest static void authorizedPermissionAndUserModeReadAreRequired() {
        Loan_Applications__c loan = fixture(true);
        FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
            'FT_Submit_Loan_Applications' => true
        };
        List<FT_LoanUserAccessGuard.Result> results = FT_LoanUserAccessGuard.check(
            new List<FT_LoanUserAccessGuard.Request>{request(loan.Id, 'SUBMIT')});
        System.assertEquals(1, results.size());
        System.assertEquals(true, results[0].allowed);
        System.assertEquals('AUTHORIZED', results[0].code);
    }

    @IsTest static void missingPermissionIsDenied() {
        Loan_Applications__c loan = fixture(true);
        FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
            'FT_Submit_Loan_Applications' => false
        };
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{request(loan.Id, 'SUBMIT')});
            System.assert(false, 'Missing Loan Officer permission must fail closed.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
    }

    @IsTest static void invalidAndMixedActionsAreDenied() {
        Loan_Applications__c loan = fixture(true);
        FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
            'FT_Submit_Loan_Applications' => true,
            'FT_Review_Loan_Applications' => true
        };
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{
                request(loan.Id, 'SUBMIT'), request(loan.Id, 'REVIEW')});
            System.assert(false, 'Mixed action batches must fail closed.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{request(loan.Id, 'APPROVE')});
            System.assert(false, 'Unknown actions must fail closed.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
    }

    @IsTest static void reviewerPermissionAloneCannotAuthorizeDecision() {
        Loan_Applications__c loan = fixture(true);
        FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
            'FT_Review_Loan_Applications' => true
        };
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{request(loan.Id, 'REVIEW')});
            System.assert(false, 'A reviewer permission and visible loan do not prove work-item assignment.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
    }

    @IsTest static void nullRecordIsDenied() {
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{request(null, 'SUBMIT')});
            System.assert(false, 'Null loan Id must fail closed.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
    }

    @IsTest static void missingRequiredDocumentsBlockSubmission() {
        Loan_Applications__c loan = fixture(false);
        FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
            'FT_Submit_Loan_Applications' => true
        };
        try {
            FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{
                request(loan.Id, 'SUBMIT')});
            System.assert(false, 'Submission must fail when required documents are missing.');
        } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
        }
    }

    @IsTest static void restrictedUserWithoutLoanCrudOrFlsIsDenied() {
        User user = restrictedUser();
        System.runAs(user) {
            Loan_Applications__c loan = fixture(true);
            FT_LoanUserAccessGuard.testPermissionOverrides = new Map<String, Boolean>{
                'FT_Submit_Loan_Applications' => true
            };
            try {
                FT_LoanUserAccessGuard.check(new List<FT_LoanUserAccessGuard.Request>{
                    request(loan.Id, 'SUBMIT')});
                System.assert(false, 'A restricted user without loan access must be denied in user mode.');
            } catch (FT_LoanUserAccessGuard.AccessDeniedException expected) {
                System.assert(expected.getMessage().startsWith('FT_ACCESS_DENIED'));
            }
        }
    }
}