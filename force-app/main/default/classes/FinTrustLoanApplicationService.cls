public with sharing class FinTrustLoanApplicationService {
    public static List<Loan_Applications__c> forAccount(Id accountId) {
        return forAccounts(accountId == null ? null : new Set<Id>{accountId});
    }
    public static List<Loan_Applications__c> forAccounts(Set<Id> accountIds) {
        Set<Id> ids = new Set<Id>();
        if (accountIds != null) {
            for (Id candidate : accountIds) {
                if (candidate != null && candidate.getSObjectType() == Account.SObjectType) ids.add(candidate);
            }
        }
        if (ids.isEmpty()) return new List<Loan_Applications__c>();
        return [SELECT Id, Name, Customer__c, Opportunity__c, Requested_Amount__c,
                Loan_Status__c, Document_Count__c, Verified_Document_Count__c, All_Documents_Verified__c,
                (SELECT Id, Name, Document_Type__c, Verified__c, Received_On__c, Document_Reference__c
                 FROM Loan_Documents__r ORDER BY Id)
                FROM Loan_Applications__c WHERE Customer__c IN :ids
                WITH USER_MODE ORDER BY Id];
    }
}