import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import queue from '@salesforce/apex/DisputeDeskController.queue';

const COLUMNS = [
    { label: 'Dispute', fieldName: 'recordUrl', type: 'url', initialWidth: 120,
        typeAttributes: { label: { fieldName: 'name' }, target: '_self' } },
    { label: 'Customer', fieldName: 'customer', wrapText: true },
    { label: 'Reason', fieldName: 'reason', wrapText: true },
    { label: 'Amount', fieldName: 'amount', type: 'currency', initialWidth: 110 },
    { label: 'Card', fieldName: 'cardType', initialWidth: 80 },
    { label: 'Status', fieldName: 'status', wrapText: true },
    { label: 'Next deadline', fieldName: 'nextDeadline', type: 'date-local', initialWidth: 130,
        typeAttributes: { month: 'short', day: '2-digit' } },
    { label: 'For', fieldName: 'nextDeadlineType', wrapText: true },
    { label: 'Time left', fieldName: 'timeLeft', initialWidth: 120,
        cellAttributes: { class: { fieldName: 'timeClass' } } },
    { label: 'Risk', fieldName: 'riskLevel', initialWidth: 80 }
];

const VIEWS = [
    { view: 'all', label: 'Open', key: 'openCount' },
    { view: 'overdue', label: 'Overdue', key: 'overdue' },
    { view: 'soon', label: 'Due in 3 business days', key: 'dueSoon' },
    { view: 'high', label: 'High risk', key: 'highRisk' },
    { view: 'evidence', label: 'Waiting on evidence', key: 'evidenceNeeded' }
];

export default class DisputeQueue extends LightningElement {
    columns = COLUMNS;
    view = 'all';
    summary;

    connectedCallback() {
        this.load();
    }

    get tiles() {
        return VIEWS.map((v) => ({
            ...v,
            count: this.summary ? this.summary[v.key] : '–',
            className: `tile tile-${v.view}${v.view === this.view ? ' tile-active' : ''}`
        }));
    }

    get rows() {
        return (this.summary?.rows ?? []).map((r) => ({
            ...r,
            timeLeft: this.timeLeft(r),
            timeClass: r.urgency === 'overdue' ? 'slds-text-color_error' : r.urgency === 'soon' ? 'slds-text-color_warning' : ''
        }));
    }

    get hasRows() {
        return this.rows.length > 0;
    }

    get emptyText() {
        return this.summary ? 'No disputes in this view.' : 'Loading disputes…';
    }

    timeLeft(r) {
        if (!r.nextDeadline) {
            return '';
        }
        if (r.urgency === 'overdue') {
            return 'Overdue';
        }
        if (r.businessDaysLeft === 0) {
            return 'Due today';
        }
        return `${r.businessDaysLeft} business day${r.businessDaysLeft === 1 ? '' : 's'}`;
    }

    handleView(event) {
        this.view = event.currentTarget.dataset.view;
        this.load();
    }

    async load() {
        try {
            this.summary = await queue({ view: this.view });
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not load disputes',
                    message: error?.body?.message || error?.message || 'Unknown error',
                    variant: 'error'
                })
            );
        }
    }
}
