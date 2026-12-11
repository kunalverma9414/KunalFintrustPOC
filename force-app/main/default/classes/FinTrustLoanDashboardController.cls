/** DRAFT: not compiled, deployed or executed in Salesforce. Read operations only. */
public with sharing class FinTrustLoanDashboardController {
    private static final Integer PAGE_SIZE = 200;
    public class LoanRow {
        @AuraEnabled public Id id {get;set;}
        @AuraEnabled public String applicationNumber {get;set;}
        @AuraEnabled public String customerName {get;set;}
        @AuraEnabled public Decimal requestedAmount {get;set;}
        @AuraEnabled public String loanType {get;set;}
        @AuraEnabled public String loanStatus {get;set;}
        @AuraEnabled public Decimal documentCount {get;set;}
        @AuraEnabled public Decimal verifiedDocumentCount {get;set;}
        @AuraEnabled public Boolean allDocumentsVerified {get;set;}
        @AuraEnabled public String valueCategory {get;set;}
    }
    public class LoanPage {
        @AuraEnabled public List<LoanRow> rows {get;set;}
        @AuraEnabled public Boolean hasMore {get;set;}
    }
    @TestVisible private static String literalLike(String text) {
        return '%' + text.replace('\\','\\\\').replace('%','\\%').replace('_','\\_') + '%';
    }
    private static String checkedFilter(String value, Schema.SObjectField field) {
        if (String.isBlank(value)) return null;
        for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
            if (entry.isActive() && entry.getValue() == value) return value;
        }
        throw new AuraHandledException('A filter value is no longer available. Refresh the page.');
    }
    @AuraEnabled(cacheable=true)
    public static String getFilterOptions() {
        if (!Schema.sObjectType.Loan_Applications__c.isAccessible()
            || !Loan_Applications__c.Loan_Type__c.getDescribe().isAccessible()
            || !Loan_Applications__c.Loan_Status__c.getDescribe().isAccessible()) {
            throw new AuraHandledException('Filter choices are unavailable. Check object and field access.');
        }
        // Filters cover active values across record types; these are not create/edit choices.
        Map<String,List<Map<String,String>>> choices = new Map<String,List<Map<String,String>>>();
        for (String name : new List<String>{'Loan_Type__c','Loan_Status__c'}) {
            List<Map<String,String>> entries = new List<Map<String,String>>();
            for (Schema.PicklistEntry entry : Schema.sObjectType.Loan_Applications__c.fields.getMap().get(name).getDescribe().getPicklistValues()) {
                if (entry.isActive()) entries.add(new Map<String,String>{'label'=>entry.getLabel(),'value'=>entry.getValue()});
            }
            choices.put(name, entries);
        }
        return JSON.serialize(choices);
    }
    @AuraEnabled(cacheable=true)
    public static String getLoans(String searchTerm, String loanType, String loanStatus) {
        try {
            String term = String.isBlank(searchTerm) ? '' : searchTerm.trim();
            if (term.length() > 80) throw new AuraHandledException('Search must be 80 characters or fewer.');
            loanType = checkedFilter(loanType, Loan_Applications__c.Loan_Type__c);
            loanStatus = checkedFilter(loanStatus, Loan_Applications__c.Loan_Status__c);
            String pattern = literalLike(term);
            Set<Id> customerIds = new Set<Id>();
            Boolean canReadCustomer = Schema.sObjectType.Account.isAccessible()
                && Schema.sObjectType.Account.fields.Name.isAccessible();
            // Customer search never uses system-mode relationship traversal.
            if (term != '' && canReadCustomer) {
                List<Account> matches = [SELECT Id FROM Account WHERE Name LIKE :pattern
                    WITH USER_MODE ORDER BY Id LIMIT 201];
                if (matches.size() > PAGE_SIZE) {
                    throw new AuraHandledException('Too many matching customers. Enter a more specific search.');
                }
                for (Account customer : matches) customerIds.add(customer.Id);
            }
            String soql = 'SELECT Id, Name, Customer__c, Requested_Amount__c, Loan_Type__c, '
                + 'Loan_Status__c, Document_Count__c, Verified_Document_Count__c, '
                + 'All_Documents_Verified__c, Loan_Value_Category__c FROM Loan_Applications__c';
            List<String> predicates = new List<String>();
            Map<String,Object> binds = new Map<String,Object>();
            if (term != '') {
                predicates.add('(Name LIKE :pattern OR Customer__c IN :customerIds)');
                binds.put('pattern', pattern); binds.put('customerIds', customerIds);
            }
            if (loanType != null) { predicates.add('Loan_Type__c = :loanType'); binds.put('loanType',loanType); }
            if (loanStatus != null) { predicates.add('Loan_Status__c = :loanStatus'); binds.put('loanStatus',loanStatus); }
            if (!predicates.isEmpty()) soql += ' WHERE ' + String.join(predicates,' AND ');
            soql += ' ORDER BY Name, Id LIMIT 201';
            // Dynamic counterpart of WITH USER_MODE. All user input is bound, never concatenated.
            List<Loan_Applications__c> loans = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
            LoanPage page = new LoanPage();
            page.hasMore = loans.size() > PAGE_SIZE;
            if (page.hasMore) loans.remove(PAGE_SIZE);
            Set<Id> visibleLoanCustomers = new Set<Id>();
            for (Loan_Applications__c loan : loans) if (loan.Customer__c != null) visibleLoanCustomers.add(loan.Customer__c);
            Map<Id,Account> customers = new Map<Id,Account>();
            if (canReadCustomer && !visibleLoanCustomers.isEmpty()) {
                customers = new Map<Id,Account>([SELECT Id, Name FROM Account
                    WHERE Id IN :visibleLoanCustomers WITH USER_MODE LIMIT 200]);
            }
            page.rows = new List<LoanRow>();
            for (Loan_Applications__c loan : loans) {
                LoanRow row = new LoanRow();
                row.id=loan.Id; row.applicationNumber=loan.Name;
                row.customerName=customers.containsKey(loan.Customer__c) ? customers.get(loan.Customer__c).Name : null;
                row.requestedAmount=loan.Requested_Amount__c;
                row.loanType=loan.Loan_Type__c; row.loanStatus=loan.Loan_Status__c;
                row.documentCount=loan.Document_Count__c;
                row.verifiedDocumentCount=loan.Verified_Document_Count__c;
                row.allDocumentsVerified=loan.All_Documents_Verified__c;
                row.valueCategory=loan.Loan_Value_Category__c;
                page.rows.add(row);
            }
            return JSON.serialize(page);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            // Do not disclose SOQL, record values, stack traces or raw security errors.
            throw new AuraHandledException('Unable to load loans. Check your access or contact your administrator.');
        }
    }
}