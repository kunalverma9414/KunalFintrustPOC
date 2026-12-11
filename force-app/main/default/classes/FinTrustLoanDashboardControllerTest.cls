/** DRAFT: nine proposed tests. No SeeAllData, persistent users or production-record DML. */
@IsTest
private class FinTrustLoanDashboardControllerTest {
    private static FinTrustLoanDashboardController.LoanPage getPage(String term, String typeValue, String statusValue) {
        return (FinTrustLoanDashboardController.LoanPage)JSON.deserialize(
            FinTrustLoanDashboardController.getLoans(term,typeValue,statusValue),
            FinTrustLoanDashboardController.LoanPage.class);
    }
    @IsTest static void activeFilterValuesAreAvailable() {
        String result=FinTrustLoanDashboardController.getFilterOptions();
        Map<String,Object> choices=(Map<String,Object>)JSON.deserializeUntyped(result);
        System.assert(choices.containsKey('Loan_Type__c'));
        System.assert(result.contains('Home Loan')); System.assert(result.contains('Business Loan'));
        System.assert(choices.containsKey('Loan_Status__c'));
    }
    @TestSetup static void setupData() {
        Account customer = new Account(Name='FT M3 Fictional Customer');
        insert as system customer;
        insert as system new List<Loan_Applications__c>{
            new Loan_Applications__c(Customer__c=customer.Id, Loan_Type__c='Home Loan',
                Loan_Status__c='Draft', Requested_Amount__c=500000),
            new Loan_Applications__c(Customer__c=customer.Id, Loan_Type__c='Business Loan',
                Loan_Status__c='Submitted', Requested_Amount__c=1500000)
        };
    }
    @IsTest static void listsLoansAndAmounts() {
        Test.startTest();
        FinTrustLoanDashboardController.LoanPage page=getPage(null,null,null);
        Test.stopTest();
        System.assertEquals(2,page.rows.size()); System.assertEquals(false,page.hasMore);
        Decimal total=0;
        for (FinTrustLoanDashboardController.LoanRow row:page.rows) {
            System.assertNotEquals(null,row.id); System.assertNotEquals(null,row.applicationNumber);
            System.assertEquals('FT M3 Fictional Customer',row.customerName);
            System.assertEquals(false,row.allDocumentsVerified);
            System.assertEquals(0,row.documentCount); total+=row.requestedAmount;
        }
        System.assertEquals(2000000,total);
    }
    @IsTest static void searchesNumberAndCustomer() {
        Loan_Applications__c loan=[SELECT Name FROM Loan_Applications__c WITH SYSTEM_MODE LIMIT 1];
        System.assertEquals(1,getPage(loan.Name,null,null).rows.size());
        System.assertEquals(2,getPage('Fictional Customer',null,null).rows.size());
    }
    @IsTest static void filtersAndCombines() {
        System.assertEquals(1,getPage(null,'Home Loan',null).rows.size());
        System.assertEquals(1,getPage(null,null,'Submitted').rows.size());
        System.assertEquals(0,getPage('Fictional','Home Loan','Submitted').rows.size());
    }
    @IsTest static void emptyAndLiteralSearches() {
        for (String term:new List<String>{'NO_MATCH_9471', '%', '_', '\' OR Name != \'x'}) {
            System.assertEquals(0,getPage(term,null,null).rows.size());
        }
        System.assertEquals('%a\\%b\\_c%',FinTrustLoanDashboardController.literalLike('a%b_c'));
    }
    @IsTest static void invalidInputsFail() {
        Boolean rejected=false;
        try { getPage(null,'INVALID',null); }
        catch (AuraHandledException ex) { rejected=true; }
        System.assert(rejected);
        String longTerm=''; for(Integer i=0;i<81;i++) longTerm+='a';
        rejected=false;
        try { getPage(longTerm,null,null); }
        catch (AuraHandledException ex) { rejected=true; }
        System.assert(rejected);
    }
    @IsTest static void documentRollupsAreReturned() {
        Loan_Applications__c loan=[SELECT Id FROM Loan_Applications__c WITH SYSTEM_MODE LIMIT 1];
        insert as system new Loan_Document__c(Loan_Application__c=loan.Id,Document_Type__c='Identity Proof',Verified__c=true);
        FinTrustLoanDashboardController.LoanPage page=getPage(null,null,null);
        Boolean found=false;
        for(FinTrustLoanDashboardController.LoanRow row:page.rows) if(row.id==loan.Id) {
            found=true; System.assertEquals(1,row.documentCount);
            System.assertEquals(1,row.verifiedDocumentCount); System.assertEquals(true,row.allDocumentsVerified);
        }
        System.assert(found);
    }
    @IsTest static void boundsLoanResults() {
        List<Loan_Applications__c> extra=new List<Loan_Applications__c>();
        for(Integer i=0;i<199;i++) extra.add(new Loan_Applications__c(Loan_Status__c='Draft'));
        insert as system extra;
        Test.startTest();
        FinTrustLoanDashboardController.LoanPage page=getPage(null,null,null);
        Test.stopTest();
        System.assertEquals(200,page.rows.size()); System.assertEquals(true,page.hasMore);
    }
    @IsTest static void overlyBroadCustomerSearchFailsExplicitly() {
        List<Account> customers=new List<Account>();
        for(Integer i=0;i<201;i++) customers.add(new Account(Name='FT M3 Broad '+i));
        insert as system customers;
        Boolean rejected=false;
        try { getPage('FT M3 Broad',null,null); }
        catch(AuraHandledException ex) { rejected=true; }
        System.assert(rejected);
    }
}