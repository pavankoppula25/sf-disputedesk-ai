import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getInsight from '@salesforce/apex/DisputeDeskController.getInsight';
import saveEvidence from '@salesforce/apex/DisputeDeskController.saveEvidence';
import reanalyze from '@salesforce/apex/DisputeDeskController.reanalyze';
import createLetter from '@salesforce/apex/DisputeDeskController.createLetter';
import saveLetter from '@salesforce/apex/DisputeDeskController.saveLetter';

export default class DisputeInsight extends LightningElement {
    @api recordId;
    insight;
    error;
    busy = false;
    wired;
    letterType;

    @wire(getInsight, { disputeId: '$recordId' })
    handleInsight(result) {
        this.wired = result;
        if (result.data) {
            this.insight = result.data;
            this.error = undefined;
            if (!this.letterType) {
                this.letterType = result.data.suggestedLetters?.[0] ?? result.data.letterTypes?.[0];
            }
        } else if (result.error) {
            this.error = result.error?.body?.message || 'Could not load the dispute analysis.';
        }
    }

    get hasConfidence() {
        return this.insight?.confidence !== null && this.insight?.confidence !== undefined;
    }
    get noticeText() {
        return this.insight?.noticeTimely === false ? 'Reported more than 60 days after the statement' : 'Reported within the 60-day notice window';
    }
    get noticeClass() {
        return this.insight?.noticeTimely === false ? 'late' : 'slds-text-color_weak';
    }
    get riskClass() {
        return `risk risk-${this.insight?.riskLevel}`;
    }
    get hasSignals() {
        return this.insight?.riskSignals?.length > 0;
    }
    get hasDeadlines() {
        return this.deadlines.length > 0;
    }
    get deadlines() {
        return (this.insight?.deadlines ?? []).map((d) => ({
            ...d,
            badgeClass: `badge badge-${d.state}`,
            badge: this.badgeText(d)
        }));
    }
    get evidence() {
        return this.insight?.evidence ?? [];
    }
    get evidenceCount() {
        return this.evidence.length;
    }
    get providedCount() {
        return this.evidence.filter((e) => e.provided).length;
    }
    get hasLiability() {
        return !!this.insight?.liabilityRule;
    }
    get liabilityText() {
        const v = this.insight?.maxLiability;
        return v === null || v === undefined ? 'Needs review' : new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(v);
    }
    get hasSuggested() {
        return this.insight?.suggestedLetters?.length > 0;
    }
    get suggestedText() {
        return (this.insight?.suggestedLetters ?? []).join(', ');
    }
    get letterOptions() {
        return (this.insight?.letterTypes ?? []).map((t) => ({ label: t, value: t }));
    }
    get letters() {
        return (this.insight?.letters ?? []).map((l) => ({
            ...l,
            isDraft: l.status !== 'Sent',
            statusText: l.status === 'Sent' ? `Sent ${l.sentOn ?? ''}` : 'Draft',
            statusClass: l.status === 'Sent' ? 'sent' : 'draft'
        }));
    }
    get noNotes() {
        return !this.insight?.notes;
    }

    badgeText(d) {
        if (d.state === 'overdue') {
            return 'Overdue';
        }
        if (d.businessDaysLeft === 0) {
            return 'Due today';
        }
        return `${d.businessDaysLeft} business day${d.businessDaysLeft === 1 ? '' : 's'}`;
    }

    async handleEvidence(event) {
        const label = event.target.dataset.label;
        const checked = event.target.checked;
        const provided = this.evidence.filter((e) => (e.label === label ? checked : e.provided)).map((e) => e.label);
        await this.run(() => saveEvidence({ disputeId: this.recordId, provided }), 'Evidence saved');
    }

    handleLetterType(event) {
        this.letterType = event.detail.value;
    }

    async handleDraftLetter() {
        if (!this.letterType) {
            return;
        }
        await this.run(() => createLetter({ disputeId: this.recordId, letterType: this.letterType }), 'Letter drafted');
    }

    async handleSaveLetter(event) {
        const letterId = event.target.dataset.id;
        const markSent = event.target.dataset.send === 'true';
        const area = this.template.querySelector(`lightning-textarea[data-id="${letterId}"]`);
        const body = area ? area.value : undefined;
        await this.run(() => saveLetter({ letterId, body, markSent }), markSent ? 'Letter marked sent' : 'Letter saved');
    }

    async handleReanalyze() {
        await this.run(() => reanalyze({ disputeId: this.recordId }), 'Dispute re-analyzed');
    }

    async run(action, successMessage) {
        this.busy = true;
        try {
            await action();
            await refreshApex(this.wired);
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
            this.toast(successMessage, '', 'success');
        } catch (error) {
            this.toast('Something went wrong', error?.body?.message || error?.message || 'Unknown error', 'error');
        } finally {
            this.busy = false;
        }
    }

    async handleCopy() {
        try {
            await navigator.clipboard.writeText(this.insight.notes);
            this.toast('Case notes copied', '', 'success');
        } catch (e) {
            this.toast('Could not copy', 'Select the notes and copy them manually.', 'warning');
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
