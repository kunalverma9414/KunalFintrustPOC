trigger FT_ProtectApprovalDocuments on Loan_Document__c (before insert, before update, before delete) {
    Set<Id> parents = new Set<Id>();
    List<Loan_Document__c> rows = Trigger.isDelete ? Trigger.old : Trigger.new;
    for (Loan_Document__c row : rows) parents.add(row.Loan_Application__c);
    if (Trigger.isUpdate) for (Loan_Document__c row : Trigger.old) parents.add(row.Loan_Application__c);
    Set<Id> protectedParents = new Set<Id>();
    for (ProcessInstance pi : [SELECT TargetObjectId FROM ProcessInstance WHERE TargetObjectId IN :parents AND ProcessDefinition.DeveloperName = 'FinTrust_Loan_Approval']) protectedParents.add(pi.TargetObjectId);
    for (Loan_Document__c row : rows) {
        if (protectedParents.contains(row.Loan_Application__c) || (Trigger.isUpdate && protectedParents.contains(Trigger.oldMap.get(row.Id).Loan_Application__c))) row.addError('FinTrust approval documents are frozen after native submission.');
    }
}