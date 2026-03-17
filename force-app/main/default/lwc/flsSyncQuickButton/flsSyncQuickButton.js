import { LightningElement, track } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import syncAllFieldsForObjectAura from "@salesforce/apex/FLSSyncService.syncAllFieldsForObjectAura";
import syncAllFieldsForObjectAsync from "@salesforce/apex/FLSSyncService.syncAllFieldsForObjectAsync";

export default class FlsSyncQuickButton extends LightningElement {
  @track objectName = "";
  @track isLoading = false;
  @track syncResult = null;
  @track showResults = false;
  @track useAsync = false;

  get isDisabled() {
    return !this.objectName || this.isLoading;
  }

  get hasErrors() {
    return (
      this.syncResult &&
      this.syncResult.errors &&
      this.syncResult.errors.length > 0
    );
  }

  get hasDetails() {
    return (
      this.syncResult &&
      this.syncResult.details &&
      this.syncResult.details.length > 0
    );
  }

  get errorList() {
    return this.syncResult?.errors || [];
  }

  get detailsList() {
    return this.syncResult?.details || [];
  }

  handleObjectChange(event) {
    this.objectName = event.target.value.trim();
    this.showResults = false;
    this.syncResult = null;
  }

  handleAsyncChange(event) {
    this.useAsync = event.target.checked;
  }

  handleClear() {
    this.objectName = "";
    this.showResults = false;
    this.syncResult = null;
  }

  async handleClick() {
    if (!this.objectName || !this.objectName.trim()) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Validation Error",
          message: "Please enter a valid Object API Name",
          variant: "error"
        })
      );
      return;
    }

    this.isLoading = true;
    this.showResults = false;
    this.syncResult = null;

    try {
      if (this.useAsync) {
        const jobId = await syncAllFieldsForObjectAsync({
          objectApiName: this.objectName.trim()
        });
        this.dispatchEvent(
          new ShowToastEvent({
            title: "FLS Sync Job Queued",
            message: `Job ID: ${jobId}. Check debug logs for results.`,
            variant: "info",
            mode: "sticky"
          })
        );
      } else {
        const result = await syncAllFieldsForObjectAura({
          objectApiName: this.objectName.trim()
        });
        this.syncResult = result;
        this.showResults = true;

        const msg = `Added: ${result.flsAdded} | Updated: ${result.flsUpdated} | Removed: ${result.flsRemoved} | Fields Processed: ${result.fieldsProcessed}`;

        if (result.errors && result.errors.length > 0) {
          this.dispatchEvent(
            new ShowToastEvent({
              title: "FLS Sync Completed with Errors",
              message: msg,
              variant: "warning"
            })
          );
        } else {
          this.dispatchEvent(
            new ShowToastEvent({
              title: "FLS Sync Complete",
              message: msg,
              variant: "success"
            })
          );
        }
      }
    } catch (error) {
      const errorMessage =
        error.body?.message || error.message || "Unknown error occurred";

      const isCpuLimitError =
        errorMessage.includes("CPU time limit") ||
        errorMessage.includes("Apex CPU");

      if (isCpuLimitError && !this.useAsync) {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "CPU Limit Exceeded",
            message:
              "Too many fields to process synchronously. Please enable 'Run Asynchronously' and try again.",
            variant: "error",
            mode: "sticky"
          })
        );
      } else {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error",
            message: errorMessage,
            variant: "error"
          })
        );
      }

      this.syncResult = {
        errors: [errorMessage],
        flsAdded: 0,
        flsUpdated: 0,
        flsRemoved: 0,
        fieldsProcessed: 0
      };
      this.showResults = true;
    } finally {
      this.isLoading = false;
    }
  }
}
