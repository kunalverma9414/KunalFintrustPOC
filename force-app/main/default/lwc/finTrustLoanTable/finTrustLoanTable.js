import { LightningElement, api } from 'lwc';
const COLUMNS = [
    { label: 'Application', fieldName: 'applicationNumber', type: 'text' },
    { label: 'Customer', fieldName: 'customerDisplay', type: 'text' },
    { label: 'Loan type', fieldName: 'loanType', type: 'text' },
    { label: 'Status', fieldName: 'loanStatus', type: 'text' },
    { label: 'Requested amount (USD)', fieldName: 'requestedAmount', type: 'currency',
        typeAttributes: { currencyCode: 'USD', minimumFractionDigits: 0, maximumFractionDigits: 0 } },
    { label: 'Documents verified', fieldName: 'verificationDisplay', type: 'text' },
    { label: 'All verified', fieldName: 'allDocumentsVerified', type: 'boolean' },
    { label: 'Value category', fieldName: 'valueCategory', type: 'text' },
    { type: 'action', typeAttributes: { rowActions: [{ label: 'Open application', name: 'open' }] } }
];
export default class FinTrustLoanTable extends LightningElement {
    @api rows = [];
    columns = COLUMNS;
    get hasRows() { return this.rows.length > 0; }
    get displayRows() {
        return this.rows.map(row => ({ ...row,
            customerDisplay: row.customerName || 'Not available',
            verificationDisplay: `${row.verifiedDocumentCount ?? 0} / ${row.documentCount ?? 0}`
        }));
    }
    handleRowAction(event) {
        if (event.detail.action.name === 'open') {
            this.dispatchEvent(new CustomEvent('openloan', { detail: { recordId: event.detail.row.id } }));
        }
    }
}