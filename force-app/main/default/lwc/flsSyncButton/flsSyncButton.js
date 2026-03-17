import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import syncFieldsAura from '@salesforce/apex/FLSSyncService.syncFieldsAura';
import syncAllFieldsForObjectAura from '@salesforce/apex/FLSSyncService.syncAllFieldsForObjectAura';
import syncAllFieldsAura from '@salesforce/apex/FLSSyncService.syncAllFieldsAura';
import getAvailableObjects from '@salesforce/apex/FLSSyncService.getAvailableObjects';
import getMappingInfo from '@salesforce/apex/FLSSyncService.getMappingInfo';
import getFieldPermissions from '@salesforce/apex/FLSPermissionEditorController.getFieldPermissions';
import updateFieldPermissions from '@salesforce/apex/FLSPermissionEditorController.updateFieldPermissions';
import hasFlsSyncAccess from '@salesforce/apex/FLSPermissionEditorController.hasFlsSyncAccess';

export default class FlsSyncButton extends LightningElement {
    @track syncMode = 'edit';
    @track fieldNames = '';
    @track selectedObject = '';
    @track objectOptions = [];
    @track isLoading = false;
    @track showResults = false;
    @track result = null;
    @track mappings = [];
    @track showMappings = false;
    @track editFieldName = '';
    @track permissions = [];
    @track permissionsRetrieved = false;
    @track hasSyncAccess = false;
    originalPermissions = [];

    allSyncModeOptions = [
        { label: 'Edit Permissions', value: 'edit' },
        { label: 'Specific Fields', value: 'specific' },
        { label: 'All Fields for Object', value: 'object' },
        { label: 'All Differing Fields', value: 'all' }
    ];

    get syncModeOptions() {
        if (this.hasSyncAccess) {
            return this.allSyncModeOptions;
        } else {
            return [{ label: 'Edit Permissions', value: 'edit' }];
        }
    }

    connectedCallback() {
        this.checkAccess();
        this.loadObjects();
        this.loadMappings();
    }

    async checkAccess() {
        try {
            this.hasSyncAccess = await hasFlsSyncAccess();
        } catch (error) {
            console.error('Error checking sync access:', error);
            this.hasSyncAccess = false;
        }
    }

    async loadObjects() {
        try {
            const objects = await getAvailableObjects();
            this.objectOptions = objects.map(obj => ({ label: obj, value: obj }));
        } catch (error) {
            this.showToast('Error', 'Failed to load objects: ' + this.getErrorMessage(error), 'error');
        }
    }

    async loadMappings() {
        try {
            const mappingData = await getMappingInfo();
            this.mappings = Object.keys(mappingData).map(profile => ({
                profile: profile,
                permissionSet: mappingData[profile]
            }));
        } catch (error) {
            console.error('Failed to load mappings:', error);
        }
    }

    handleSyncModeChange(event) {
        this.syncMode = event.detail.value;
        this.showResults = false;
        this.result = null;
    }

    handleFieldNamesChange(event) {
        this.fieldNames = event.detail.value;
    }

    handleObjectChange(event) {
        this.selectedObject = event.detail.value;
    }

    toggleMappings() {
        this.showMappings = !this.showMappings;
    }

    get isSpecificMode() {
        return this.syncMode === 'specific';
    }

    get isObjectMode() {
        return this.syncMode === 'object';
    }

    get isAllMode() {
        return this.syncMode === 'all';
    }

    get isEditMode() {
        return this.syncMode === 'edit';
    }

    get isNotEditMode() {
        return this.syncMode !== 'edit';
    }

    get isRetrieveDisabled() {
        return !this.editFieldName || this.isLoading;
    }

    get isSaveDisabled() {
        return this.isLoading || !this.hasChanges();
    }

    get hasPermissions() {
        return this.permissions.length > 0;
    }

    get isSyncDisabled() {
        if (this.isLoading) return true;
        if (this.syncMode === 'edit') return true;
        if (this.syncMode === 'specific' && !this.fieldNames.trim()) return true;
        if (this.syncMode === 'object' && !this.selectedObject) return true;
        return false;
    }

    get hasMappings() {
        return this.mappings.length > 0;
    }

    get mappingsButtonLabel() {
        return this.showMappings ? 'Hide Mappings' : 'Show Mappings (' + this.mappings.length + ')';
    }

    get syncModeHelpText() {
        switch(this.syncMode) {
            case 'edit':
                return 'Edit permission set FLS';
            case 'specific':
                return 'Sync FLS profile to permission set for the specified field';
            case 'object':
                return 'Sync FLS profile to permission set for the specified object';
            case 'all':
                return 'Sync FLS profile to permission set for all differing fields';
            default:
                return '';
        }
    }

    get hasErrors() {
        return this.result && this.result.errors && this.result.errors.length > 0;
    }

    get hasDetails() {
        return this.result && this.result.details && this.result.details.length > 0;
    }

    get resultSummary() {
        if (!this.result) return '';
        return `Fields: ${this.result.fieldsProcessed} | Added: ${this.result.flsAdded} | Updated: ${this.result.flsUpdated} | Removed: ${this.result.flsRemoved} | Skipped: ${this.result.skipped}`;
    }

    get resultVariant() {
        if (!this.result) return 'base';
        if (this.result.errors && this.result.errors.length > 0) return 'warning';
        if (this.result.flsAdded > 0 || this.result.flsUpdated > 0 || this.result.flsRemoved > 0) return 'success';
        return 'base';
    }

    async handleSync() {
        this.isLoading = true;
        this.showResults = false;
        this.result = null;

        try {
            let syncResult;

            if (this.syncMode === 'specific') {
                const fields = this.fieldNames.split(/[,\n]/).map(f => f.trim()).filter(f => f);
                if (fields.length === 0) {
                    this.showToast('Error', 'Please enter at least one field name', 'error');
                    return;
                }
                syncResult = await syncFieldsAura({ fieldApiNames: fields });
            } else if (this.syncMode === 'object') {
                if (!this.selectedObject) {
                    this.showToast('Error', 'Please select an object', 'error');
                    return;
                }
                syncResult = await syncAllFieldsForObjectAura({ objectApiName: this.selectedObject });
            } else {
                syncResult = await syncAllFieldsAura();
            }

            this.result = syncResult;
            this.showResults = true;

            const totalSynced = syncResult.flsAdded + syncResult.flsUpdated + syncResult.flsRemoved;
            
            if (syncResult.errors && syncResult.errors.length > 0) {
                this.showToast('Completed with Errors', 
                    `Synced ${totalSynced} FLS entries with ${syncResult.errors.length} error(s)`, 
                    'warning');
            } else if (totalSynced > 0) {
                this.showToast('Success', 
                    `Successfully synced ${totalSynced} FLS entries (Added: ${syncResult.flsAdded}, Updated: ${syncResult.flsUpdated}, Removed: ${syncResult.flsRemoved})`, 
                    'success');
            } else {
                this.showToast('No Changes', 'All FLS entries are already in sync', 'info');
            }

        } catch (error) {
            this.showToast('Error', 'Sync failed: ' + this.getErrorMessage(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleEditFieldChange(event) {
        this.editFieldName = event.target.value;
        this.permissions = [];
        this.permissionsRetrieved = false;
    }

    async handleRetrievePermissions() {
        if (!this.editFieldName || !this.editFieldName.includes('.')) {
            this.showToast('Error', 'Please enter a valid field name (e.g., Account.FieldName__c)', 'error');
            return;
        }

        this.isLoading = true;
        try {
            const result = await getFieldPermissions({ fieldApiName: this.editFieldName });
            this.permissions = result.map(perm => ({
                permissionSetId: perm.permissionSetId,
                permissionSetName: perm.permissionSetName,
                profileLabel: perm.profileLabel,
                permissionSetUrl: `/${perm.permissionSetId}`,
                canRead: perm.canRead,
                canEdit: perm.canEdit,
                fieldPermissionId: perm.fieldPermissionId
            }));
            this.originalPermissions = JSON.parse(JSON.stringify(this.permissions));
            this.permissionsRetrieved = true;
            
            if (this.permissions.length === 0) {
                this.showToast('No Permissions', 'No permission sets found with FLS for this field', 'info');
            }
        } catch (error) {
            this.showToast('Error', this.getErrorMessage(error), 'error');
            this.permissions = [];
            this.permissionsRetrieved = true;
        } finally {
            this.isLoading = false;
        }
    }

    handlePermissionChange(event) {
        const permSetName = event.target.dataset.id;
        const field = event.target.dataset.field;
        const isChecked = event.target.checked;

        this.permissions = this.permissions.map(perm => {
            if (perm.permissionSetName === permSetName) {
                if (field === 'read') {
                    perm.canRead = isChecked;
                    if (!isChecked) {
                        perm.canEdit = false;
                    }
                } else if (field === 'edit') {
                    perm.canEdit = isChecked;
                    if (isChecked) {
                        perm.canRead = true;
                    }
                }
            }
            return perm;
        });
    }

    handleSelectAll(event) {
        const field = event.target.dataset.field;
        const isChecked = event.target.checked;

        this.permissions = this.permissions.map(perm => {
            if (field === 'read') {
                perm.canRead = isChecked;
                if (!isChecked) {
                    perm.canEdit = false;
                }
            } else if (field === 'edit') {
                perm.canEdit = isChecked;
                if (isChecked) {
                    perm.canRead = true;
                }
            }
            return perm;
        });
    }

    get allReadChecked() {
        return this.permissions.length > 0 && this.permissions.every(perm => perm.canRead);
    }

    get allEditChecked() {
        return this.permissions.length > 0 && this.permissions.every(perm => perm.canEdit);
    }

    hasChanges() {
        if (this.permissions.length !== this.originalPermissions.length) {
            return true;
        }

        for (let i = 0; i < this.permissions.length; i++) {
            const current = this.permissions[i];
            const original = this.originalPermissions.find(p => p.permissionSetName === current.permissionSetName);
            
            if (!original || current.canRead !== original.canRead || current.canEdit !== original.canEdit) {
                return true;
            }
        }

        return false;
    }

    async handleSavePermissions() {
        this.isLoading = true;
        try {
            const permissionsToUpdate = this.permissions.map(perm => ({
                fieldPermissionId: perm.fieldPermissionId,
                permissionSetId: perm.permissionSetId,
                fieldApiName: this.editFieldName,
                canRead: perm.canRead,
                canEdit: perm.canEdit
            }));

            await updateFieldPermissions({ permissions: permissionsToUpdate });
            
            this.originalPermissions = JSON.parse(JSON.stringify(this.permissions));
            this.showToast('Success', 'Permissions updated successfully', 'success');
        } catch (error) {
            this.showToast('Error', this.getErrorMessage(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    getErrorMessage(error) {
        if (error.body && error.body.message) return error.body.message;
        if (error.message) return error.message;
        return JSON.stringify(error);
    }
}
