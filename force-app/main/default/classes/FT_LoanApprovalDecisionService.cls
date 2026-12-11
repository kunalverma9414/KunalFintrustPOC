/**
 * FinTrust native approval decision adapter (local proposal; not org-validated).
 * The decision is bound to one pending ProcessInstanceWorkitem assigned directly
 * to the current user. It never writes Loan_Status__c. Salesforce's native
 * approval engine applies the configured fixed final actions.
 */
public with sharing class FT_LoanApprovalDecisionService {
    public class Request {
        @InvocableVariable(required=true) public Id workItemId;
        @InvocableVariable(required=true) public String decision;
        @InvocableVariable public String comments;
    }
    public class Result {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String code;
    }
    public class DecisionDeniedException extends Exception {}

    public class WorkItemFacts {
        @TestVisible private Id actorId;
        @TestVisible private Id targetId;
        @TestVisible private String processStatus;
        @TestVisible private String loanStatus;
        @TestVisible private Boolean documentsReady;
    }

    @TestVisible private static Boolean testReviewerPermission;

    @InvocableMethod(label='FinTrust Decide Assigned Loan Work Item'
        description='Approves or rejects only pending loan work items assigned directly to the current user.')
    public static List<Result> decide(List<Request> requests) {
        validateBatchShape(requests);
        if (!hasReviewerPermission()) deny();

        Set<Id> workItemIds = new Set<Id>();
        for (Request request : requests) workItemIds.add(request.workItemId);

        Map<Id, ProcessInstanceWorkitem> workItems = new Map<Id, ProcessInstanceWorkitem>();
        try {
            for (ProcessInstanceWorkitem item : [
                SELECT Id, ActorId, ProcessInstance.Status, ProcessInstance.TargetObjectId
                FROM ProcessInstanceWorkitem
                WHERE Id IN :workItemIds
                WITH USER_MODE
            ]) workItems.put(item.Id, item);
        } catch (Exception ignored) {
            deny();
        }
        if (workItems.size() != workItemIds.size()) deny();

        Set<Id> loanIds = new Set<Id>();
        for (ProcessInstanceWorkitem item : workItems.values()) {
            Id targetId = item.ProcessInstance.TargetObjectId;
            if (targetId == null || targetId.getSObjectType() != Loan_Applications__c.SObjectType) deny();
            loanIds.add(targetId);
        }

        Map<Id, Loan_Applications__c> loans = new Map<Id, Loan_Applications__c>();
        try {
            for (Loan_Applications__c loan : [
                SELECT Id, Loan_Status__c, Loan_Type__c,
                    (SELECT Id, Document_Type__c, Verified__c FROM Loan_Documents__r)
                FROM Loan_Applications__c
                WHERE Id IN :loanIds
                WITH USER_MODE
            ]) loans.put(loan.Id, loan);
        } catch (Exception ignored) {
            deny();
        }
        if (loans.size() != loanIds.size()) deny();

        List<Approval.ProcessRequest> nativeRequests = new List<Approval.ProcessRequest>();
        for (Request request : requests) {
            ProcessInstanceWorkitem item = workItems.get(request.workItemId);
            Loan_Applications__c loan = loans.get(item.ProcessInstance.TargetObjectId);
            List<Loan_Document__c> documents = loan.Loan_Documents__r;
            FT_LoanDocumentReadiness.Result readiness = FT_LoanDocumentReadiness.evaluate(
                loan.Loan_Type__c, documents);
            WorkItemFacts facts = new WorkItemFacts();
            facts.actorId = item.ActorId;
            facts.targetId = item.ProcessInstance.TargetObjectId;
            facts.processStatus = item.ProcessInstance.Status;
            facts.loanStatus = loan.Loan_Status__c;
            facts.documentsReady = readiness.ready;
            validateDecisionFacts(facts, request, UserInfo.getUserId());

            Approval.ProcessWorkitemRequest nativeRequest = new Approval.ProcessWorkitemRequest();
            nativeRequest.setWorkitemId(String.valueOf(request.workItemId));
            nativeRequest.setAction(request.decision);
            if (request.comments != null) nativeRequest.setComments(request.comments.trim());
            nativeRequests.add(nativeRequest);
        }

        List<Approval.ProcessResult> nativeResults;
        try {
            nativeResults = Approval.process(nativeRequests);
        } catch (Exception ignored) {
            deny();
        }
        List<Result> results = new List<Result>();
        for (Approval.ProcessResult nativeResult : nativeResults) {
            Result result = new Result();
            result.success = nativeResult.isSuccess();
            result.code = nativeResult.isSuccess() ? 'NATIVE_DECISION_ACCEPTED' : 'NATIVE_DECISION_FAILED';
            results.add(result);
        }
        return results;
    }

    private static Boolean hasReviewerPermission() {
        if (Test.isRunningTest() && testReviewerPermission != null) return testReviewerPermission;
        return FeatureManagement.checkPermission('FT_Review_Loan_Applications');
    }

    @TestVisible private static void validateBatchShape(List<Request> requests) {
        if (requests == null || requests.isEmpty() || requests.size() > 200) deny();
        Set<Id> seen = new Set<Id>();
        for (Request request : requests) {
            if (request == null || request.workItemId == null
                || request.workItemId.getSObjectType() != ProcessInstanceWorkitem.SObjectType
                || seen.contains(request.workItemId)) deny();
            seen.add(request.workItemId);
        }
    }

    @TestVisible private static void validateDecisionFacts(
        WorkItemFacts facts, Request request, Id currentUserId
    ) {
        if (facts == null || request == null || currentUserId == null
            || facts.actorId != currentUserId
            || facts.targetId == null
            || facts.targetId.getSObjectType() != Loan_Applications__c.SObjectType
            || facts.processStatus != 'Pending'
            || (facts.loanStatus != 'Submitted' && facts.loanStatus != 'Under Review')
            || facts.documentsReady != true
            || (request.decision != 'Approve' && request.decision != 'Reject')
            || (request.decision == 'Reject' && String.isBlank(request.comments))) deny();
    }

    private static void deny() {
        throw new DecisionDeniedException('FT_APPROVAL_DECISION_DENIED: the current user cannot decide this work item.');
    }
}