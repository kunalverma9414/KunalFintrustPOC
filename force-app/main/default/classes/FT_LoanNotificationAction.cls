public with sharing class FT_LoanNotificationAction {
    public class Request {
        @InvocableVariable(required=true) public String correlationId;
        @InvocableVariable(required=true) public String status;
        @InvocableVariable(required=true) public Boolean fictional;
    }
    public class Result {
        @InvocableVariable public String outcome;
        @InvocableVariable public String jobId;
    }
    @InvocableMethod(label='FinTrust Fictional Notification (Draft Disabled)'
        description='Mock-only draft. Never indicates actual delivery; performs no record queries or writes.')
    public static List<Result> enqueue(List<Request> requests) {
        List<Result> results=new List<Result>();
        if(requests==null) return results;
        List<FT_LoanNotificationClient.Payload> items=new List<FT_LoanNotificationClient.Payload>();
        Set<String> seen=new Set<String>();
        List<Integer> acceptedPositions=new List<Integer>();
        for(Request req:requests) {
            Result result=new Result(); results.add(result);
            if(requests.size()>200 || req==null || req.fictional!=true
                || !FT_LoanNotificationClient.valid(req.correlationId,req.status)) {
                result.outcome='INVALID_INPUT'; continue;
            }
            String key=req.correlationId+':'+req.status;
            if(seen.contains(key)) { result.outcome='DUPLICATE_IN_BATCH';continue; }
            seen.add(key);
            if(!Test.isRunningTest()) { result.outcome='DRAFT_DISABLED'; continue; }
            items.add(new FT_LoanNotificationClient.Payload(req.correlationId,req.status));
            acceptedPositions.add(results.size()-1);
        }
        if(!items.isEmpty()) {
            if(Limits.getQueueableJobs()>=Limits.getLimitQueueableJobs()) {
                for(Integer i:acceptedPositions) results[i].outcome='QUEUE_LIMIT';
            } else {
                try {
                    String jobId=String.valueOf(System.enqueueJob(new FT_LoanNotificationQueueable(items)));
                    for(Integer i:acceptedPositions) { results[i].outcome='QUEUED';results[i].jobId=jobId; }
                } catch(Exception ex) {
                    for(Integer i:acceptedPositions) results[i].outcome='ENQUEUE_FAILED';
                }
            }
        }
        return results;
    }
}