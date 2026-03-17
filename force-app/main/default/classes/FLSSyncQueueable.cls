public class FLSSyncQueueable implements Queueable {
  private String objectApiName;

  public FLSSyncQueueable(String objectApiName) {
    this.objectApiName = objectApiName;
  }

  public void execute(QueueableContext context) {
    FLSSyncService service = new FLSSyncService();
    FLSSyncService.FLSSyncResult result = service.syncAllFieldsForObject(
      objectApiName
    );

    System.debug('FLS Sync completed for ' + objectApiName);
    System.debug('Fields Processed: ' + result.fieldsProcessed);
    System.debug('FLS Added: ' + result.flsAdded);
    System.debug('FLS Updated: ' + result.flsUpdated);
    System.debug('FLS Removed: ' + result.flsRemoved);
    System.debug('Errors: ' + result.errors.size());

    if (!result.errors.isEmpty()) {
      for (String error : result.errors) {
        System.debug('ERROR: ' + error);
      }
    }
  }
}
