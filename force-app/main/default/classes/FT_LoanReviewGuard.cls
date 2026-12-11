/** Read-only guard. Adds no data model or access grant. Needed because a no-op flow branch
 * must not successfully complete an approval background step. Background execution is restricted
 * to Automated Process; submission checks use USER_MODE. Review this context before activation. */
public without sharing class FT_LoanReviewGuard {
    public class Request {
        @InvocableVariable(required=true) public Id recordId;
        @InvocableVariable(required=true) public String targetState;
        @InvocableVariable(required=true) public Boolean userContext;
        @InvocableVariable public Boolean verifyAfterUpdate;
    }
    public class GuardException extends Exception {}
    @InvocableMethod(label='FinTrust Assert Loan Transition'
        description='Read-only fail-closed guard. A failure must fault the approval background step.')
    public static void check(List<Request> requests) {
        if(requests==null || requests.isEmpty() || requests.size()>200 || requests[0]==null) fail();
        Set<Id> ids=new Set<Id>(); Boolean userContext=requests[0].userContext;
        for(Request req:requests) {
            if(req==null || req.recordId==null || req.recordId.getSObjectType()!=Loan_Applications__c.SObjectType
                || req.userContext==null || req.userContext!=userContext
                || !new Set<String>{'Submitted','Under Review','Approved','Rejected'}.contains(req.targetState)) fail();
            if(req.targetState=='Submitted' && !userContext) fail();
            if(req.targetState!='Submitted' && userContext) fail();
            ids.add(req.recordId);
        }
        if(!userContext && !Test.isRunningTest() && UserInfo.getUserType()!='AutomatedProcess') fail();
        String query='SELECT Id, FT_Automation_Demo__c, Loan_Status__c, Customer__c, Opportunity__c, '+
            'Application_Date__c, Loan_Type__c, Requested_Amount__c, '+
            'All_Documents_Verified__c, Opportunity__r.AccountId FROM Loan_Applications__c WHERE Id IN :ids';
        Map<Id,Loan_Applications__c> loans=new Map<Id,Loan_Applications__c>(
            (List<Loan_Applications__c>)Database.queryWithBinds(query,new Map<String,Object>{'ids'=>ids},
                userContext ? AccessLevel.USER_MODE : AccessLevel.SYSTEM_MODE));
        for(Request req:requests) {
            Loan_Applications__c loan=loans.get(req.recordId);
            if(loan==null || !loan.FT_Automation_Demo__c) fail();
            String expected=req.targetState=='Submitted' ? 'Draft' :
                req.targetState=='Under Review' ? 'Submitted' : 'Under Review';
            Boolean stateMatches=loan.Loan_Status__c==(req.verifyAfterUpdate==true ? req.targetState : expected);
            // The synchronous prepare-review step can already have advanced Submitted to Under Review.
            if(req.verifyAfterUpdate==true && req.targetState=='Submitted' && loan.Loan_Status__c=='Under Review') stateMatches=true;
            if(!stateMatches) fail();
            if(loan.Customer__c==null || loan.Opportunity__c==null || loan.Application_Date__c==null
                || String.isBlank(loan.Loan_Type__c) || loan.Requested_Amount__c==null
                || loan.Requested_Amount__c<=0 || loan.Application_Date__c>Date.today()
                || loan.Opportunity__r.AccountId!=loan.Customer__c) fail();
            if(req.targetState=='Approved' && !loan.All_Documents_Verified__c) fail();
        }
    }
    private static void fail() {
        throw new GuardException('FT_REVIEW_GUARD: scope, readiness, access or transition is invalid. No approval completion is confirmed.');
    }
}