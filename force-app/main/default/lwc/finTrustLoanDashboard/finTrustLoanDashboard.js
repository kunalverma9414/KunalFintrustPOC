import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getFilterOptions from '@salesforce/apex/FinTrustLoanDashboardController.getFilterOptions';
import getLoans from '@salesforce/apex/FinTrustLoanDashboardController.getLoans';

export default class FinTrustLoanDashboard extends NavigationMixin(LightningElement) {
    searchTerm = '';
    loanType = '';
    loanStatus = '';
    rows = [];
    isLoading = true;
    error = '';
    hasMore = false;
    filterError = '';
    typeOptions = [{ label: 'All loan types', value: '' }];
    statusOptions = [{ label: 'All statuses', value: '' }];
    requestVersion = 0;
    @wire(getFilterOptions) picklists({ data, error }) {
        if (data) {
            try {
                const choices = JSON.parse(data);
                this.typeOptions = [{ label: 'All loan types', value: '' }, ...(choices.Loan_Type__c || [])];
                this.statusOptions = [{ label: 'All statuses', value: '' }, ...(choices.Loan_Status__c || [])];
                this.filterError = '';
            } catch {
                this.filterError = 'Filter choices could not be read. Refresh the page.';
            }
        } else if (error) {
            this.filterError = 'Filter choices could not be loaded. Check object and field access.';
        }
    }
    connectedCallback() { this.loadLoans(); }
    disconnectedCallback() { this.requestVersion += 1; }
    get busy() { return this.isLoading; }
    get summary() { return `${this.rows.length} applications shown · USD`; }
    handleSearch(event) { this.searchTerm = event.target.value; }
    handleType(event) { this.loanType = event.detail.value; this.loadLoans(); }
    handleStatus(event) { this.loanStatus = event.detail.value; this.loadLoans(); }
    handleSubmit(event) { event.preventDefault(); this.loadLoans(); }
    handleReset() {
        this.searchTerm = ''; this.loanType = ''; this.loanStatus = ''; this.loadLoans();
    }
    async loadLoans() {
        const version = ++this.requestVersion;
        this.isLoading = true; this.error = ''; this.rows = []; this.hasMore = false;
        try {
            const payload = await getLoans({ searchTerm: this.searchTerm.trim(),
                loanType: this.loanType || null, loanStatus: this.loanStatus || null });
            if (version !== this.requestVersion) return;
            const result = JSON.parse(payload);
            this.rows = result.rows || []; this.hasMore = Boolean(result.hasMore);
        } catch (error) {
            if (version === this.requestVersion) {
                this.error = error?.body?.message || 'Unable to load loan applications. Try again.';
            }
        } finally {
            if (version === this.requestVersion) this.isLoading = false;
        }
    }
    handleOpen(event) {
        // Only navigate to a row in the currently displayed, server-authorized result.
        const id = event.detail.recordId;
        if (!this.rows.some(row => row.id === id)) return;
        this[NavigationMixin.Navigate]({ type: 'standard__recordPage',
            attributes: { recordId: id, objectApiName: 'Loan_Applications__c', actionName: 'view' } });
    }
}