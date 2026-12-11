@IsTest
private class FT_NativeApprovalAcceptanceTest {
    static User submitter() { return [SELECT Id FROM User WHERE Username='kunalverma9414.e511a76063fc@agentforce.com' LIMIT 1]; }
    static User reviewer() { return [SELECT Id FROM User WHERE Username='epic.69d928bdca14@orgfarm.salesforce.com' LIMIT 1]; }
    static Loan_Applications__c loan(Boolean completeDocs) {
        Loan_Applications__c l=new Loan_Applications__c(Loan_Status__c='Draft',Loan_Type__c='Personal Loan',Requested_Amount__c=1000,Application_Date__c=Date.today(),FT_Automation_Demo__c=true);
        insert as system l;
        if(completeDocs) {
            List<Loan_Document__c> ds=new List<Loan_Document__c>();
            for(String t:new List<String>{'Identity Proof','Income Proof','Address Proof'}) ds.add(new Loan_Document__c(Loan_Application__c=l.Id,Document_Type__c=t,Verified__c=true));
            insert as system ds;
        }
        return l;
    }
    static Approval.ProcessResult submit(Id id) {
        Approval.ProcessSubmitRequest req=new Approval.ProcessSubmitRequest();req.setObjectId(id);req.setProcessDefinitionNameOrId('FinTrust_Loan_Approval');req.setSkipEntryCriteria(false);return Approval.process(req);
    }
    @IsTest static void approveAndReject() {
        for(String decision:new List<String>{'Approve','Reject'}) {
            Id loanId; Id itemId;
            System.runAs(submitter()) {
                Loan_Applications__c l=loan(true);loanId=l.Id;
                Approval.ProcessResult r=submit(l.Id);System.assert(r.isSuccess());itemId=r.getNewWorkitemIds()[0];
                System.assertEquals('Submitted',[SELECT Loan_Status__c FROM Loan_Applications__c WHERE Id=:loanId].Loan_Status__c);
                System.assertEquals(reviewer().Id,[SELECT ActorId FROM ProcessInstanceWorkitem WHERE Id=:itemId].ActorId);
                FT_LoanApprovalDecisionService.Request bad=new FT_LoanApprovalDecisionService.Request();bad.workItemId=itemId;bad.decision=decision;bad.comments='Unauthorized POC decision';
                Boolean denied=false;try { FT_LoanApprovalDecisionService.decide(new List<FT_LoanApprovalDecisionService.Request>{bad}); }catch(Exception e){denied=true;}System.assert(denied,'Submitter must not decide reviewer work item');
                Loan_Document__c d=[SELECT Id,Verified__c FROM Loan_Document__c WHERE Loan_Application__c=:loanId LIMIT 1];d.Verified__c=false;
                System.assertEquals(false,Database.update(d,false).isSuccess(),'Pending documents must be frozen');
            }
            System.runAs(reviewer()) {
                FT_LoanApprovalDecisionService.Request req=new FT_LoanApprovalDecisionService.Request();req.workItemId=itemId;req.decision=decision;req.comments='Fictional FinTrust POC acceptance';
                System.assertEquals(true,FT_LoanApprovalDecisionService.decide(new List<FT_LoanApprovalDecisionService.Request>{req})[0].success);
                System.assertEquals(decision=='Approve'?'Approved':'Rejected',[SELECT Loan_Status__c FROM Loan_Applications__c WHERE Id=:loanId].Loan_Status__c);
            }
        }
    }
    @IsTest static void eligibilityAndStatusBypass() {
        System.runAs(submitter()) {
            Loan_Applications__c l=loan(false);
            Boolean denied=false;try{submit(l.Id);}catch(Exception e){denied=true;}System.assert(denied,'Missing documents must fail eligibility');
            for(String status:new List<String>{'Submitted','Under Review','Approved','Rejected'}) {
                l.Loan_Status__c=status;
                Database.SaveResult r=Database.update(l,false);System.assertEquals(false,r.isSuccess(),'Direct status bypass '+status);
            }
            Loan_Applications__c forged=new Loan_Applications__c(Loan_Status__c='Approved',Requested_Amount__c=1000);
            System.assertEquals(false,Database.insert(forged,false).isSuccess());
        }
        System.runAs(reviewer()) {
            Loan_Applications__c l=loan(true);Boolean denied=false;try{submit(l.Id);}catch(Exception e){denied=true;}System.assert(denied,'Reviewer cannot submit');
        }
    }
}