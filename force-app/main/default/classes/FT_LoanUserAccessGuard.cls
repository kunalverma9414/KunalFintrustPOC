/** Fail-closed interactive guard for user-context Flows. Does not grant access.
 * Submission can be authorized by the custom permission plus USER_MODE record/CRUD/FLS checks.
 * REVIEW is deliberately denied until the native approval work-item ID is bound and verified;
 * a permission and access to a Loan Application alone do not prove reviewer assignment.
 * Custom Permission definitions and grants are deliberately outside this deployment package.
 */
public inherited sharing class FT_LoanUserAccessGuard {
    public class Request {
        @InvocableVariable(required=true) public Id recordId;
        @InvocableVariable(required=true) public String actionName;
    }
    public class Result {
        @InvocableVariable public Boolean allowed;
        @InvocableVariable public String code;
    }
    public class AccessDeniedException extends Exception {}

    @TestVisible private static Map<String, Boolean> testPermissionOverrides;

    @InvocableMethod(label='FinTrust Check Loan User Permission'
        description='Checks the caller permission and user-mode loan visibility; does not change access.')
    public static List<Result> check(List<Request> requests) {
        if (requests == null || requests.isEmpty() || requests.size() > 200) deny();
        Set<Id> loanIds = new Set<Id>();
        String actionName;
        for (Request request : requests) {
            if (request == null || request.recordId == null
                || request.recordId.getSObjectType() != Loan_Applications__c.SObjectType
                || (request.actionName != 'SUBMIT' && request.actionName != 'REVIEW')
                || (actionName != null && actionName != request.actionName)) deny();
            actionName = request.actionName;
            loanIds.add(request.recordId);
        }
        String permissionName = actionName == 'SUBMIT'
            ? 'FT_Submit_Loan_Applications' : 'FT_Review_Loan_Applications';
        if (!hasPermission(permissionName)) deny();

        // The current request contract has no ApprovalWorkItem ID. Never authorize a
        // reviewer based only on a permission and record visibility.
        if (actionName == 'REVIEW') deny();

        Map<Id, Loan_Applications__c> visibleLoans = new Map<Id, Loan_Applications__c>();
        try {
            for (Loan_Applications__c loan : [
                SELECT Id, Loan_Status__c, Loan_Type__c,
                    (SELECT Id, Document_Type__c, Verified__c FROM Loan_Documents__r)
                FROM Loan_Applications__c WHERE Id IN :loanIds WITH USER_MODE
            ]) visibleLoans.put(loan.Id, loan);
        } catch (Exception ignored) {
            deny();
        }
        if (visibleLoans.size() != loanIds.size()) deny();
        if (!Loan_Applications__c.SObjectType.getDescribe().isAccessible()) deny();
        if (actionName == 'SUBMIT') {
            if (!Loan_Applications__c.SObjectType.getDescribe().isUpdateable()
                || !Loan_Applications__c.Loan_Status__c.getDescribe().isUpdateable()) deny();
            for (Loan_Applications__c loan : visibleLoans.values()) {
                if (loan.Loan_Status__c != 'Draft'
                    || !FT_LoanDocumentReadiness.evaluate(loan.Loan_Type__c,
                        loan.Loan_Documents__r).ready) deny();
            }
        }
        for (String fieldName : new List<String>{'Loan_Status__c','Loan_Type__c',
            'Requested_Amount__c','All_Documents_Verified__c','Customer__c',
            'Opportunity__c','Application_Date__c','FT_Automation_Demo__c'}) {
            if (!Loan_Applications__c.SObjectType.getDescribe().fields.getMap().get(fieldName).getDescribe().isAccessible()) deny();
        }

        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            result.allowed = true;
            result.code = 'AUTHORIZED';
            results.add(result);
        }
        return results;
    }

    private static Boolean hasPermission(String permissionName) {
        if (Test.isRunningTest() && testPermissionOverrides != null
            && testPermissionOverrides.containsKey(permissionName)) {
            return testPermissionOverrides.get(permissionName);
        }
        return FeatureManagement.checkPermission(permissionName);
    }

    private static void deny() {
        throw new AccessDeniedException('FT_ACCESS_DENIED: caller is not authorized for this loan action.');
    }
}