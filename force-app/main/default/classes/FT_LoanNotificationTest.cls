@IsTest(SeeAllData=false)
private class FT_LoanNotificationTest {
    private class Mock implements HttpCalloutMock {
        Integer code; String body; Boolean timeout;
        Mock(Integer code,String body,Boolean timeout) { this.code=code;this.body=body;this.timeout=timeout; }
        public HttpResponse respond(HttpRequest req) {
            System.assertEquals('POST',req.getMethod());
            System.assertEquals('callout:FT_Loan_Notification/notifications',req.getEndpoint());
            System.assertNotEquals(null,req.getHeader('Idempotency-Key'));
            Map<String,Object> payload=(Map<String,Object>)JSON.deserializeUntyped(req.getBody());
            System.assertEquals(true,payload.get('fictional'));
            List<Object> items=(List<Object>)payload.get('notifications');
            for(Object obj:items) {
                Map<String,Object> item=(Map<String,Object>)obj;
                System.assertEquals(new Set<String>{'correlationId','status','idempotencyKey','fictional'},item.keySet());
                System.assert(String.valueOf(item.get('correlationId')).startsWith('FT-DEMO-'));
            }
            if(timeout) throw new CalloutException('Fictional simulated timeout; must never be echoed.');
            HttpResponse res=new HttpResponse();res.setStatusCode(code);res.setBody(body);return res;
        }
    }
    private static List<FT_LoanNotificationClient.Payload> one() {
        return new List<FT_LoanNotificationClient.Payload>{new FT_LoanNotificationClient.Payload('FT-DEMO-TEST-1','Approved')};
    }
    private static void outcome(Integer httpCode,String body,Boolean timeout,String expected,Boolean retryable) {
        Test.setMock(HttpCalloutMock.class,new Mock(httpCode,body,timeout));
        FT_LoanNotificationClient.Outcome result=FT_LoanNotificationClient.send(one());
        System.assertEquals(expected,result.code);System.assertEquals(retryable,result.retryable);
        System.assertEquals(expected=='ACCEPTED',result.accepted);
    }
    @IsTest static void success() { outcome(202,'{"accepted":true,"acceptedCount":1}',false,'ACCEPTED',false); }
    @IsTest static void badRequest() { outcome(400,'private remote body',false,'BAD_REQUEST',false); }
    @IsTest static void unauthorized() { outcome(401,'private remote body',false,'AUTH_ERROR',false); }
    @IsTest static void forbidden() { outcome(403,'private remote body',false,'AUTH_ERROR',false); }
    @IsTest static void rateLimited() { outcome(429,'private remote body',false,'RATE_LIMITED',true); }
    @IsTest static void serverFailure() { outcome(500,'private remote body',false,'REMOTE_ERROR',true); }
    @IsTest static void timeoutFailure() { outcome(200,'',true,'TRANSPORT_ERROR',true); }
    @IsTest static void malformedJson() { outcome(200,'not JSON',false,'MALFORMED_RESPONSE',false); }
    @IsTest static void wrongAcknowledgement() { outcome(200,'{"accepted":true,"acceptedCount":0}',false,'MALFORMED_RESPONSE',false); }
    @IsTest static void missingAcknowledgement() { outcome(200,'{}',false,'MALFORMED_RESPONSE',false); }
    @IsTest static void unexpectedHttp() { outcome(302,'',false,'HTTP_ERROR',false); }
    @IsTest static void invalidInput() {
        System.assertEquals('INVALID_INPUT',FT_LoanNotificationClient.send(null).code);
        List<FT_LoanNotificationClient.Payload> items=one();items[0].correlationId='REAL-CUSTOMER';
        System.assertEquals('INVALID_INPUT',FT_LoanNotificationClient.send(items).code);
        items=one();items[0].fictional=false;
        System.assertEquals('INVALID_INPUT',FT_LoanNotificationClient.send(items).code);
        System.assertEquals(false,FT_LoanNotificationClient.valid('FT-DEMO-OK','Draft'));
        System.assertEquals(0,FT_LoanNotificationAction.enqueue(null).size());
    }
    private static FT_LoanNotificationAction.Request request(String key) {
        FT_LoanNotificationAction.Request r=new FT_LoanNotificationAction.Request();
        r.correlationId=key;r.status='Approved';r.fictional=true;return r;
    }
    @IsTest static void bulkInvocableOneJob() {
        List<FT_LoanNotificationAction.Request> requests=new List<FT_LoanNotificationAction.Request>();
        for(Integer i=0;i<200;i++) requests.add(request('FT-DEMO-BULK-'+i));
        Test.setMock(HttpCalloutMock.class,new Mock(202,'{"accepted":true,"acceptedCount":200}',false));
        Test.startTest();
        List<FT_LoanNotificationAction.Result> results=FT_LoanNotificationAction.enqueue(requests);
        System.assertEquals(200,results.size());System.assertEquals(1,Limits.getQueueableJobs());
        for(FT_LoanNotificationAction.Result r:results) {System.assertEquals('QUEUED',r.outcome);System.assertEquals(results[0].jobId,r.jobId);}
        Id jobId=(Id)results[0].jobId;
        Test.stopTest();
        AsyncApexJob job=[SELECT Status,NumberOfErrors FROM AsyncApexJob WHERE Id=:jobId];
        System.assertEquals('Completed',job.Status);System.assertEquals(0,job.NumberOfErrors);
    }
    @IsTest static void duplicatesAndNullInputs() {
        Test.setMock(HttpCalloutMock.class,new Mock(202,'{"accepted":true,"acceptedCount":1}',false));
        Test.startTest();
        List<FT_LoanNotificationAction.Result> result=FT_LoanNotificationAction.enqueue(
            new List<FT_LoanNotificationAction.Request>{request('FT-DEMO-SAME'),request('FT-DEMO-SAME'),null});
        System.assertEquals('QUEUED',result[0].outcome);
        System.assertEquals('DUPLICATE_IN_BATCH',result[1].outcome);
        System.assertEquals('INVALID_INPUT',result[2].outcome);Test.stopTest();
    }
    @IsTest static void oversizeRejected() {
        List<FT_LoanNotificationAction.Request> requests=new List<FT_LoanNotificationAction.Request>();
        for(Integer i=0;i<201;i++) requests.add(request('FT-DEMO-OVER-'+i));
        for(FT_LoanNotificationAction.Result r:FT_LoanNotificationAction.enqueue(requests)) System.assertEquals('INVALID_INPUT',r.outcome);
        System.assertEquals(0,Limits.getQueueableJobs());
    }
    // Trusted, rollback-isolated setup for business-rule tests, not a CRUD/FLS access test.
    // API 67+ defaults plain DML to USER_MODE. Keep fixture operations explicit.
    // System-mode DML still runs the org's validation rules and automation.
    private static Loan_Applications__c fixture(String status,Boolean demo) {
        Account account=new Account(Name='FT Module 4 fictional test household');insert as system account;
        Opportunity opp=new Opportunity(Name='FT Module 4 fictional opportunity',AccountId=account.Id,
            StageName='Qualification',CloseDate=Date.today().addDays(10));insert as system opp;
        Loan_Applications__c loan=new Loan_Applications__c(Customer__c=account.Id,Opportunity__c=opp.Id,
            Application_Date__c=Date.today(),Loan_Type__c='Home Loan',Requested_Amount__c=1000,
            Loan_Status__c=status,FT_Automation_Demo__c=demo);
        insert as system loan;return loan;
    }
    private static FT_LoanReviewGuard.Request guard(Id id,String target,Boolean verify) {
        FT_LoanReviewGuard.Request r=new FT_LoanReviewGuard.Request();r.recordId=id;
        r.targetState=target;r.userContext=false;r.verifyAfterUpdate=verify;return r;
    }
    @IsTest static void unverifiedDocumentsCannotApproveByNormalDml() {
        Loan_Applications__c loan=fixture('Under Review',true);
        loan.Loan_Status__c='Approved';
        // Exercise normal DML validation, independently of the caller's field grants.
        Database.SaveResult result=Database.update(loan,false,AccessLevel.SYSTEM_MODE);
        System.assertEquals(false,result.isSuccess(),'Existing validation must block normal DML.');
        System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,result.getErrors()[0].getStatusCode());
        System.assertEquals('Under Review',[SELECT Loan_Status__c FROM Loan_Applications__c WHERE Id=:loan.Id WITH SYSTEM_MODE].Loan_Status__c);
        try { FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Approved',false)});System.assert(false,'Guard must reject missing documents'); }
        catch(FT_LoanReviewGuard.GuardException expected) {System.assert(expected.getMessage().startsWith('FT_REVIEW_GUARD'));}
    }
    @IsTest static void verifiedDocumentsAllowNormalDml() {
        Loan_Applications__c loan=fixture('Under Review',true);
        insert as system new List<Loan_Document__c>{
            new Loan_Document__c(Loan_Application__c=loan.Id,Document_Type__c='Identity Proof',Verified__c=true,Document_Reference__c='FT-DEMO-M4-ID'),
            new Loan_Document__c(Loan_Application__c=loan.Id,Document_Type__c='Income Proof',Verified__c=true,Document_Reference__c='FT-DEMO-M4-INCOME')};
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Approved',false)});
        loan.Loan_Status__c='Approved';update as system loan;
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Approved',true)});
        System.assertEquals(true,[SELECT All_Documents_Verified__c FROM Loan_Applications__c WHERE Id=:loan.Id WITH SYSTEM_MODE].All_Documents_Verified__c);
    }
    @IsTest static void prepareAndRejectGuard() {
        Loan_Applications__c loan=fixture('Submitted',true);
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Under Review',false)});
        loan.Loan_Status__c='Under Review';update as system loan;
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Under Review',true)});
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Rejected',false)});
        loan.Loan_Status__c='Rejected';update as system loan;
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Rejected',true)});
    }
    @IsTest static void outOfScopeAndRepeatGuard() {
        Loan_Applications__c loan=fixture('Draft',false);
        for(String target:new List<String>{'Under Review','Approved','Rejected','Draft'}) {
            try {FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,target,false)});System.assert(false,'Scope/transition must fault');}
            catch(FT_LoanReviewGuard.GuardException expected) {System.assert(expected.getMessage().startsWith('FT_REVIEW_GUARD'));}
        }
        try {FT_LoanReviewGuard.check(null);System.assert(false,'Null must fault');}
        catch(FT_LoanReviewGuard.GuardException expected) {System.assert(expected.getMessage().startsWith('FT_REVIEW_GUARD'));}
    }
    @IsTest static void mixedVerificationFailsAndCurrentRecheckCatchesChange() {
        Loan_Applications__c loan=fixture('Under Review',true);
        List<Loan_Document__c> docs=new List<Loan_Document__c>{
            new Loan_Document__c(Loan_Application__c=loan.Id,Document_Type__c='Identity Proof',Verified__c=true),
            new Loan_Document__c(Loan_Application__c=loan.Id,Document_Type__c='Income Proof',Verified__c=false)};
        insert as system docs;
        Database.SaveResult result=Database.update(new Loan_Applications__c(Id=loan.Id,Loan_Status__c='Approved'),false,AccessLevel.SYSTEM_MODE);
        System.assertEquals(false,result.isSuccess());
        docs[1].Verified__c=true;update as system docs[1];
        FT_LoanReviewGuard.check(new List<FT_LoanReviewGuard.Request>{guard(loan.Id,'Approved',false)});
        // Simulate a document becoming unverified after the reviewer saw a ready loan.
        docs[0].Verified__c=false;update as system docs[0];
        result=Database.update(new Loan_Applications__c(Id=loan.Id,Loan_Status__c='Approved'),false,AccessLevel.SYSTEM_MODE);
        System.assertEquals(false,result.isSuccess());
        System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,result.getErrors()[0].getStatusCode());
        System.assertEquals('Under Review',[SELECT Loan_Status__c FROM Loan_Applications__c WHERE Id=:loan.Id WITH SYSTEM_MODE].Loan_Status__c);
    }

}