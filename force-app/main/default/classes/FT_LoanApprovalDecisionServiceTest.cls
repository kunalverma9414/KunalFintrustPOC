@IsTest(SeeAllData=false)
private class FT_LoanApprovalDecisionServiceTest {
    private static FT_LoanApprovalDecisionService.Request request(String decision, String comments) {
        FT_LoanApprovalDecisionService.Request value = new FT_LoanApprovalDecisionService.Request();
        value.workItemId = (Id)'04i000000000001';
        value.decision = decision;
        value.comments = comments;
        return value;
    }

    private static FT_LoanApprovalDecisionService.WorkItemFacts facts(
        Id actorId, String processStatus, String loanStatus, Boolean documentsReady
    ) {
        FT_LoanApprovalDecisionService.WorkItemFacts value =
            new FT_LoanApprovalDecisionService.WorkItemFacts();
        value.actorId = actorId;
        value.targetId = (Id)'a00000000000001';
        value.processStatus = processStatus;
        value.loanStatus = loanStatus;
        value.documentsReady = documentsReady;
        return value;
    }

    @IsTest static void assignedReviewerCanApproveAfterReadiness() {
        FT_LoanApprovalDecisionService.validateDecisionFacts(
            facts(UserInfo.getUserId(), 'Pending', 'Under Review', true),
            request('Approve', null), UserInfo.getUserId());
        System.assert(true, 'A directly assigned reviewer with ready documents passes policy checks.');
    }

    @IsTest static void rejectionRequiresComments() {
        try {
            FT_LoanApprovalDecisionService.validateDecisionFacts(
                facts(UserInfo.getUserId(), 'Pending', 'Under Review', true),
                request('Reject', '   '), UserInfo.getUserId());
            System.assert(false, 'A blank rejection reason must be rejected.');
        } catch (FT_LoanApprovalDecisionService.DecisionDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_APPROVAL_DECISION_DENIED'));
        }
    }

    @IsTest static void rejectWithCommentsPassesPolicyChecks() {
        FT_LoanApprovalDecisionService.validateDecisionFacts(
            facts(UserInfo.getUserId(), 'Pending', 'Submitted', true),
            request('Reject', 'Fictional review note'), UserInfo.getUserId());
        System.assert(true);
    }

    @IsTest static void wrongActorStaleItemAndUnreadyLoanAreDenied() {
        Id otherUserId = (Id)'005000000000001';
        List<FT_LoanApprovalDecisionService.WorkItemFacts> invalidFacts =
            new List<FT_LoanApprovalDecisionService.WorkItemFacts>{
                facts(otherUserId, 'Pending', 'Under Review', true),
                facts(UserInfo.getUserId(), 'Approved', 'Under Review', true),
                facts(UserInfo.getUserId(), 'Pending', 'Under Review', false),
                facts(UserInfo.getUserId(), 'Pending', 'Draft', true)
            };
        for (FT_LoanApprovalDecisionService.WorkItemFacts invalid : invalidFacts) {
            try {
                FT_LoanApprovalDecisionService.validateDecisionFacts(
                    invalid, request('Approve', null), UserInfo.getUserId());
                System.assert(false, 'Invalid approval state must be denied.');
            } catch (FT_LoanApprovalDecisionService.DecisionDeniedException expected) {
                System.assert(expected.getMessage().startsWith('FT_APPROVAL_DECISION_DENIED'));
            }
        }
    }

    @IsTest static void batchRejectsDuplicateAndOversizedRequests() {
        FT_LoanApprovalDecisionService.validateBatchShape(
            new List<FT_LoanApprovalDecisionService.Request>{request('Approve', null)});
        try {
            FT_LoanApprovalDecisionService.validateBatchShape(
                new List<FT_LoanApprovalDecisionService.Request>{
                    request('Approve', null), request('Reject', 'reason')});
            System.assert(false, 'Duplicate work item IDs must be rejected before native processing.');
        } catch (FT_LoanApprovalDecisionService.DecisionDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_APPROVAL_DECISION_DENIED'));
        }
        List<FT_LoanApprovalDecisionService.Request> tooMany =
            new List<FT_LoanApprovalDecisionService.Request>();
        for (Integer i = 0; i < 201; i++) {
            FT_LoanApprovalDecisionService.Request item = request('Approve', null);
            item.workItemId = (Id)('04i' + String.valueOf(i).leftPad(12, '0'));
            tooMany.add(item);
        }
        try {
            FT_LoanApprovalDecisionService.validateBatchShape(tooMany);
            System.assert(false, 'More than 200 native work items must be rejected.');
        } catch (FT_LoanApprovalDecisionService.DecisionDeniedException expected) {
            System.assert(expected.getMessage().startsWith('FT_APPROVAL_DECISION_DENIED'));
        }
    }
}