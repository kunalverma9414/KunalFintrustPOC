@IsTest
private class FinTrustLoanApplicationServiceTest {
    @IsTest static void emptyInputsUseNoQueries() {
        Integer beforeQueries = Limits.getQueries();
        System.assertEquals(0, FinTrustLoanApplicationService.forAccount(null).size());
        System.assertEquals(0, FinTrustLoanApplicationService.forAccounts(new Set<Id>{null}).size());
        System.assertEquals(beforeQueries, Limits.getQueries());
    }
    @IsTest static void documentRollupsAndFormulas() {
        Account a = new Account(Name='Fictional Module 2 Test Household'); insert a;
        Loan_Applications__c app = new Loan_Applications__c(Customer__c=a.Id, Requested_Amount__c=1000000, Loan_Status__c='Draft', Application_Date__c=Date.today()); insert app;
        List<Loan_Document__c> docs = new List<Loan_Document__c>{
            new Loan_Document__c(Loan_Application__c=app.Id, Document_Type__c='Identity Proof', Verified__c=true, Document_Reference__c='FICTIONAL-TEST-1'),
            new Loan_Document__c(Loan_Application__c=app.Id, Document_Type__c='Income Proof', Verified__c=false, Document_Reference__c='FICTIONAL-TEST-2')
        }; insert as system docs;
        app = [SELECT Document_Count__c, Verified_Document_Count__c, All_Documents_Verified__c, Estimated_Processing_Fee__c, Loan_Value_Category__c, Documents_Verified__c FROM Loan_Applications__c WHERE Id=:app.Id WITH SYSTEM_MODE];
        System.assertEquals(2,app.Document_Count__c); System.assertEquals(1,app.Verified_Document_Count__c);
        System.assertEquals(false,app.All_Documents_Verified__c); System.assertEquals(10000,app.Estimated_Processing_Fee__c);
        System.assertEquals('High Value',app.Loan_Value_Category__c); System.assertEquals(false,app.Documents_Verified__c);
        docs[1].Verified__c=true; update as system docs[1];
        app = [SELECT Verified_Document_Count__c, All_Documents_Verified__c, Documents_Verified__c FROM Loan_Applications__c WHERE Id=:app.Id WITH SYSTEM_MODE];
        System.assertEquals(2,app.Verified_Document_Count__c); System.assertEquals(true,app.All_Documents_Verified__c);
        System.assertEquals(false,app.Documents_Verified__c);
    }
    @IsTest static void serviceEnforcesCurrentUserAccess() {
        Account a = new Account(Name='Fictional Service Test Household'); insert a;
        Loan_Applications__c app = new Loan_Applications__c(Customer__c=a.Id, Requested_Amount__c=100, Loan_Status__c='Draft'); insert app;
        Boolean hasAccess = Loan_Applications__c.SObjectType.getDescribe().isAccessible();
        for (String f : new List<String>{'Customer__c','Opportunity__c','Requested_Amount__c','Loan_Status__c','Document_Count__c','Verified_Document_Count__c','All_Documents_Verified__c'}) hasAccess = hasAccess && Schema.SObjectType.Loan_Applications__c.fields.getMap().get(f).getDescribe().isAccessible();
        hasAccess = hasAccess && Loan_Document__c.SObjectType.getDescribe().isAccessible();
        for (String f : new List<String>{'Document_Type__c','Verified__c','Received_On__c','Document_Reference__c'}) hasAccess = hasAccess && Schema.SObjectType.Loan_Document__c.fields.getMap().get(f).getDescribe().isAccessible();
        Test.startTest();
        try {
            List<Loan_Applications__c> results = FinTrustLoanApplicationService.forAccounts(new Set<Id>{a.Id,null});
            System.assert(hasAccess,'User-mode query must respect permissions');
            System.assertEquals(1,results.size()); System.assertEquals(app.Id,results[0].Id);
        } catch (QueryException e) { System.assertEquals(false,hasAccess,'Authorized query must not fail'); }
        Test.stopTest();
    }
    @IsTest static void junctionSupportsManyToMany() {
        List<Loan_Applications__c> apps = new List<Loan_Applications__c>{new Loan_Applications__c(Loan_Status__c='Draft'),new Loan_Applications__c(Loan_Status__c='Draft')}; insert as system apps;
        List<Contact> people = new List<Contact>{new Contact(LastName='Fictional Alpha'),new Contact(LastName='Fictional Beta')}; insert as system people;
        List<Loan_Guarantor__c> links = new List<Loan_Guarantor__c>{new Loan_Guarantor__c(Loan_Application__c=apps[0].Id,Guarantor__c=people[0].Id),new Loan_Guarantor__c(Loan_Application__c=apps[0].Id,Guarantor__c=people[1].Id),new Loan_Guarantor__c(Loan_Application__c=apps[1].Id,Guarantor__c=people[0].Id)}; insert as system links;
        Id appId=apps[0].Id; Id contactId=people[0].Id;
        System.assertEquals(2,[SELECT COUNT() FROM Loan_Guarantor__c WHERE Loan_Application__c=:appId WITH SYSTEM_MODE]);
        System.assertEquals(2,[SELECT COUNT() FROM Loan_Guarantor__c WHERE Guarantor__c=:contactId WITH SYSTEM_MODE]);
    }
}