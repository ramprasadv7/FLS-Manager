public with sharing class FLSSyncService {
  public class FLSSyncResult {
    @AuraEnabled
    public Integer fieldsProcessed { get; set; }
    @AuraEnabled
    public Integer flsAdded { get; set; }
    @AuraEnabled
    public Integer flsUpdated { get; set; }
    @AuraEnabled
    public Integer flsRemoved { get; set; }
    @AuraEnabled
    public Integer skipped { get; set; }
    @AuraEnabled
    public List<String> errors { get; set; }
    @AuraEnabled
    public List<String> details { get; set; }

    public FLSSyncResult() {
      this.fieldsProcessed = 0;
      this.flsAdded = 0;
      this.flsUpdated = 0;
      this.flsRemoved = 0;
      this.skipped = 0;
      this.errors = new List<String>();
      this.details = new List<String>();
    }

    public Integer getTotalSynced() {
      return this.flsAdded + this.flsUpdated + this.flsRemoved;
    }
  }

  private Map<String, String> profileToPermSetMap;
  private Map<String, Id> permSetNameToId;
  private Map<Id, String> permSetIdToName;
  private Set<Id> targetPermSetIds;

  public FLSSyncService() {
    loadMappings();
  }

  private void loadMappings() {
    profileToPermSetMap = new Map<String, String>();
    permSetNameToId = new Map<String, Id>();
    permSetIdToName = new Map<Id, String>();

    List<Profile_PermissionSet_Mapping__mdt> mappings = [
      SELECT Profile_Name__c, Permission_Set_Name__c
      FROM Profile_PermissionSet_Mapping__mdt
      WHERE Profile_Name__c != NULL AND Permission_Set_Name__c != NULL
    ];

    for (Profile_PermissionSet_Mapping__mdt mapping : mappings) {
      profileToPermSetMap.put(
        mapping.Profile_Name__c,
        mapping.Permission_Set_Name__c
      );
    }

    Set<String> targetPermSetNames = new Set<String>(
      profileToPermSetMap.values()
    );

    for (PermissionSet ps : [
      SELECT Id, Name
      FROM PermissionSet
      WHERE Name IN :targetPermSetNames AND IsOwnedByProfile = FALSE
    ]) {
      permSetNameToId.put(ps.Name, ps.Id);
      permSetIdToName.put(ps.Id, ps.Name);
    }

    targetPermSetIds = new Set<Id>(permSetNameToId.values());
  }

  @AuraEnabled
  public static FLSSyncResult syncFieldsAura(List<String> fieldApiNames) {
    FLSSyncService service = new FLSSyncService();
    return service.syncFields(fieldApiNames);
  }

  @AuraEnabled
  public static FLSSyncResult syncAllFieldsForObjectAura(String objectApiName) {
    FLSSyncService service = new FLSSyncService();
    return service.syncAllFieldsForObject(objectApiName);
  }

  @AuraEnabled
  public static String syncAllFieldsForObjectAsync(String objectApiName) {
    try {
      FLSSyncQueueable queueable = new FLSSyncQueueable(objectApiName);
      Id jobId = System.enqueueJob(queueable);
      return jobId;
    } catch (Exception e) {
      throw new AuraHandledException(
        'Failed to enqueue job: ' + e.getMessage()
      );
    }
  }

  @AuraEnabled
  public static FLSSyncResult syncAllFieldsAura() {
    FLSSyncService service = new FLSSyncService();
    return service.syncAllFields();
  }

  @AuraEnabled
  public static List<String> getAvailableObjects() {
    List<String> objects = new List<String>();
    Map<String, Schema.SObjectType> globalDescribe = Schema.getGlobalDescribe();

    for (String objName : globalDescribe.keySet()) {
      Schema.DescribeSObjectResult objDescribe = globalDescribe.get(objName)
        .getDescribe();
      if (
        objDescribe.isCustom() ||
        isStandardObjectToInclude(objName, objDescribe)
      ) {
        objects.add(objName);
      }
    }

    objects.sort();
    return objects;
  }

  private static Boolean isStandardObjectToInclude(
    String objName,
    Schema.DescribeSObjectResult objDescribe
  ) {
    if (!objDescribe.isCreateable() && !objDescribe.isUpdateable()) {
      return false;
    }

    Set<String> excludedObjects = new Set<String>{
      'ActivityHistory',
      'OpenActivity',
      'NoteAndAttachment',
      'CombinedAttachment',
      'AttachedContentDocument',
      'ContentDocumentLink',
      'FeedItem',
      'FeedComment',
      'EntitySubscription'
    };

    if (excludedObjects.contains(objName)) {
      return false;
    }

    return true;
  }

  @AuraEnabled
  public static Map<String, String> getMappingInfo() {
    Map<String, String> info = new Map<String, String>();

    List<Profile_PermissionSet_Mapping__mdt> mappings = [
      SELECT Profile_Name__c, Permission_Set_Name__c
      FROM Profile_PermissionSet_Mapping__mdt
      WHERE Profile_Name__c != NULL AND Permission_Set_Name__c != NULL
    ];

    for (Profile_PermissionSet_Mapping__mdt mapping : mappings) {
      info.put(mapping.Profile_Name__c, mapping.Permission_Set_Name__c);
    }

    return info;
  }

  public FLSSyncResult syncFields(List<String> fieldApiNames) {
    FLSSyncResult result = new FLSSyncResult();

    if (profileToPermSetMap.isEmpty()) {
      result.errors.add(
        'No mappings found in Profile_PermissionSet_Mapping__mdt. Please create mapping records.'
      );
      return result;
    }

    if (fieldApiNames == null || fieldApiNames.isEmpty()) {
      result.errors.add('No fields specified for sync.');
      return result;
    }

    for (String fieldApiName : fieldApiNames) {
      if (String.isBlank(fieldApiName)) {
        continue;
      }

      if (!fieldApiName.contains('.')) {
        result.errors.add(
          'Invalid field format: ' +
            fieldApiName +
            '. Expected: ObjectName.FieldName'
        );
        continue;
      }

      syncSingleField(fieldApiName, result);
    }

    return result;
  }

  public FLSSyncResult syncAllFieldsForObject(String objectApiName) {
    FLSSyncResult result = new FLSSyncResult();

    if (profileToPermSetMap.isEmpty()) {
      result.errors.add(
        'No mappings found in Profile_PermissionSet_Mapping__mdt. Please create mapping records.'
      );
      return result;
    }

    if (String.isBlank(objectApiName)) {
      result.errors.add('Object API name is required.');
      return result;
    }

    return syncFieldsBulkified(objectApiName, result);
  }

  private FLSSyncResult syncFieldsBulkified(
    String objectApiName,
    FLSSyncResult result
  ) {
    Map<String, List<FieldPermissions>> profileFLSByField = new Map<String, List<FieldPermissions>>();

    Set<String> mappedProfileNames = profileToPermSetMap.keySet();

    for (FieldPermissions fp : [
      SELECT
        Id,
        ParentId,
        Parent.ProfileId,
        Parent.Profile.Name,
        SobjectType,
        Field,
        PermissionsRead,
        PermissionsEdit
      FROM FieldPermissions
      WHERE
        SobjectType = :objectApiName
        AND Parent.ProfileId != NULL
        AND Parent.Profile.Name IN :mappedProfileNames
      LIMIT 10000
    ]) {
      if (!profileFLSByField.containsKey(fp.Field)) {
        profileFLSByField.put(fp.Field, new List<FieldPermissions>());
      }
      profileFLSByField.get(fp.Field).add(fp);
    }

    if (profileFLSByField.isEmpty()) {
      result.details.add(
        'No fields with profile FLS found for object: ' + objectApiName
      );
      return result;
    }

    result.details.add(
      'Found ' +
        profileFLSByField.size() +
        ' fields with FLS on ' +
        objectApiName
    );

    Set<String> allFields = profileFLSByField.keySet();
    Map<String, Map<Id, FieldPermissions>> existingPermSetFLSByField = new Map<String, Map<Id, FieldPermissions>>();

    for (FieldPermissions fp : [
      SELECT Id, ParentId, SobjectType, Field, PermissionsRead, PermissionsEdit
      FROM FieldPermissions
      WHERE Field IN :allFields AND ParentId IN :targetPermSetIds
      LIMIT 10000
    ]) {
      if (!existingPermSetFLSByField.containsKey(fp.Field)) {
        existingPermSetFLSByField.put(
          fp.Field,
          new Map<Id, FieldPermissions>()
        );
      }
      existingPermSetFLSByField.get(fp.Field).put(fp.ParentId, fp);
    }

    List<FieldPermissions> allFlsToInsert = new List<FieldPermissions>();
    List<FieldPermissions> allFlsToUpdate = new List<FieldPermissions>();
    List<FieldPermissions> allFlsToDelete = new List<FieldPermissions>();

    for (String fieldName : profileFLSByField.keySet()) {
      List<FieldPermissions> profileFieldPerms = profileFLSByField.get(
        fieldName
      );
      Map<Id, FieldPermissions> existingPermSetFLS = existingPermSetFLSByField.get(
        fieldName
      );
      if (existingPermSetFLS == null) {
        existingPermSetFLS = new Map<Id, FieldPermissions>();
      }

      Map<Id, FieldPermissions> profileFLSByPermSetId = new Map<Id, FieldPermissions>();
      Set<Id> permSetIdsWithProfileFLS = new Set<Id>();

      for (FieldPermissions profileFLS : profileFieldPerms) {
        String profileName = profileFLS.Parent.Profile.Name;

        if (!profileToPermSetMap.containsKey(profileName)) {
          result.skipped++;
          continue;
        }

        String targetPermSetName = profileToPermSetMap.get(profileName);

        if (!permSetNameToId.containsKey(targetPermSetName)) {
          result.skipped++;
          continue;
        }

        Id targetPermSetId = permSetNameToId.get(targetPermSetName);
        profileFLSByPermSetId.put(targetPermSetId, profileFLS);
        permSetIdsWithProfileFLS.add(targetPermSetId);
      }

      for (Id permSetId : profileFLSByPermSetId.keySet()) {
        FieldPermissions profileFLS = profileFLSByPermSetId.get(permSetId);
        String permSetName = permSetIdToName.get(permSetId);
        String profileName = profileFLS.Parent.Profile.Name;

        if (existingPermSetFLS.containsKey(permSetId)) {
          FieldPermissions existingFLS = existingPermSetFLS.get(permSetId);

          if (
            existingFLS.PermissionsRead != profileFLS.PermissionsRead ||
            existingFLS.PermissionsEdit != profileFLS.PermissionsEdit
          ) {
            existingFLS.PermissionsRead = profileFLS.PermissionsRead;
            existingFLS.PermissionsEdit = profileFLS.PermissionsEdit;
            allFlsToUpdate.add(existingFLS);

            result.details.add(
              'UPDATE: ' + fieldName + ' | ' + profileName + ' → ' + permSetName
            );
          }
        } else {
          allFlsToInsert.add(
            new FieldPermissions(
              ParentId = permSetId,
              SobjectType = profileFLS.SobjectType,
              Field = profileFLS.Field,
              PermissionsRead = profileFLS.PermissionsRead,
              PermissionsEdit = profileFLS.PermissionsEdit
            )
          );

          result.details.add(
            'ADD: ' + fieldName + ' | ' + profileName + ' → ' + permSetName
          );
        }
      }

      for (Id permSetId : existingPermSetFLS.keySet()) {
        if (
          targetPermSetIds.contains(permSetId) &&
          !permSetIdsWithProfileFLS.contains(permSetId)
        ) {
          FieldPermissions existingFLS = existingPermSetFLS.get(permSetId);
          String permSetName = permSetIdToName.get(permSetId);
          allFlsToDelete.add(existingFLS);

          result.details.add(
            'REMOVE: ' +
              fieldName +
              ' | ' +
              permSetName +
              ' (Profile no longer has FLS)'
          );
        }
      }

      result.fieldsProcessed++;
    }

    if (!allFlsToInsert.isEmpty()) {
      Database.SaveResult[] insertResults = Database.insert(
        allFlsToInsert,
        false
      );
      for (Database.SaveResult sr : insertResults) {
        if (sr.isSuccess()) {
          result.flsAdded++;
        } else {
          result.errors.add('ADD ERROR: ' + sr.getErrors()[0].getMessage());
        }
      }
    }

    if (!allFlsToUpdate.isEmpty()) {
      Database.SaveResult[] updateResults = Database.update(
        allFlsToUpdate,
        false
      );
      for (Database.SaveResult sr : updateResults) {
        if (sr.isSuccess()) {
          result.flsUpdated++;
        } else {
          result.errors.add('UPDATE ERROR: ' + sr.getErrors()[0].getMessage());
        }
      }
    }

    if (!allFlsToDelete.isEmpty()) {
      Database.DeleteResult[] deleteResults = Database.delete(
        allFlsToDelete,
        false
      );
      for (Database.DeleteResult dr : deleteResults) {
        if (dr.isSuccess()) {
          result.flsRemoved++;
        } else {
          result.errors.add('REMOVE ERROR: ' + dr.getErrors()[0].getMessage());
        }
      }
    }

    return result;
  }

  public FLSSyncResult syncAllFields() {
    FLSSyncResult result = new FLSSyncResult();

    if (profileToPermSetMap.isEmpty()) {
      result.errors.add(
        'No mappings found in Profile_PermissionSet_Mapping__mdt. Please create mapping records.'
      );
      return result;
    }

    Set<String> allFieldsWithProfileFLS = new Set<String>();

    for (FieldPermissions fp : [
      SELECT Field
      FROM FieldPermissions
      WHERE Parent.ProfileId != NULL
      LIMIT 50000
    ]) {
      allFieldsWithProfileFLS.add(fp.Field);
    }

    if (allFieldsWithProfileFLS.isEmpty()) {
      result.details.add('No fields with profile FLS found.');
      return result;
    }

    result.details.add(
      'Found ' +
        allFieldsWithProfileFLS.size() +
        ' fields with profile FLS. Processing...'
    );

    for (String fieldName : allFieldsWithProfileFLS) {
      syncSingleField(fieldName, result);
    }

    return result;
  }

  private void syncSingleField(String fieldApiName, FLSSyncResult result) {
    try {
      List<FieldPermissions> profileFieldPerms = [
        SELECT
          Id,
          ParentId,
          Parent.ProfileId,
          Parent.Profile.Name,
          SobjectType,
          Field,
          PermissionsRead,
          PermissionsEdit
        FROM FieldPermissions
        WHERE Field = :fieldApiName AND Parent.ProfileId != NULL
      ];

      Map<Id, FieldPermissions> existingPermSetFLS = new Map<Id, FieldPermissions>();
      for (FieldPermissions fp : [
        SELECT
          Id,
          ParentId,
          SobjectType,
          Field,
          PermissionsRead,
          PermissionsEdit
        FROM FieldPermissions
        WHERE Field = :fieldApiName AND ParentId IN :targetPermSetIds
      ]) {
        existingPermSetFLS.put(fp.ParentId, fp);
      }

      Map<Id, FieldPermissions> profileFLSByPermSetId = new Map<Id, FieldPermissions>();
      Set<Id> permSetIdsWithProfileFLS = new Set<Id>();

      for (FieldPermissions profileFLS : profileFieldPerms) {
        String profileName = profileFLS.Parent.Profile.Name;

        if (!profileToPermSetMap.containsKey(profileName)) {
          result.skipped++;
          continue;
        }

        String targetPermSetName = profileToPermSetMap.get(profileName);

        if (!permSetNameToId.containsKey(targetPermSetName)) {
          result.skipped++;
          continue;
        }

        Id targetPermSetId = permSetNameToId.get(targetPermSetName);
        profileFLSByPermSetId.put(targetPermSetId, profileFLS);
        permSetIdsWithProfileFLS.add(targetPermSetId);
      }

      List<FieldPermissions> flsToInsert = new List<FieldPermissions>();
      List<FieldPermissions> flsToUpdate = new List<FieldPermissions>();
      List<FieldPermissions> flsToDelete = new List<FieldPermissions>();

      for (Id permSetId : profileFLSByPermSetId.keySet()) {
        FieldPermissions profileFLS = profileFLSByPermSetId.get(permSetId);
        String permSetName = permSetIdToName.get(permSetId);
        String profileName = profileFLS.Parent.Profile.Name;

        if (existingPermSetFLS.containsKey(permSetId)) {
          FieldPermissions existingFLS = existingPermSetFLS.get(permSetId);

          if (
            existingFLS.PermissionsRead != profileFLS.PermissionsRead ||
            existingFLS.PermissionsEdit != profileFLS.PermissionsEdit
          ) {
            existingFLS.PermissionsRead = profileFLS.PermissionsRead;
            existingFLS.PermissionsEdit = profileFLS.PermissionsEdit;
            flsToUpdate.add(existingFLS);

            result.details.add(
              'UPDATE: ' +
                fieldApiName +
                ' | ' +
                profileName +
                ' → ' +
                permSetName
            );
          }
        } else {
          flsToInsert.add(
            new FieldPermissions(
              ParentId = permSetId,
              SobjectType = profileFLS.SobjectType,
              Field = profileFLS.Field,
              PermissionsRead = profileFLS.PermissionsRead,
              PermissionsEdit = profileFLS.PermissionsEdit
            )
          );

          result.details.add(
            'ADD: ' + fieldApiName + ' | ' + profileName + ' → ' + permSetName
          );
        }
      }

      for (Id permSetId : existingPermSetFLS.keySet()) {
        if (!permSetIdsWithProfileFLS.contains(permSetId)) {
          FieldPermissions flsToRemove = existingPermSetFLS.get(permSetId);
          String permSetName = permSetIdToName.get(permSetId);

          String profileName = 'Unknown';
          for (String pName : profileToPermSetMap.keySet()) {
            if (profileToPermSetMap.get(pName) == permSetName) {
              profileName = pName;
              break;
            }
          }

          flsToDelete.add(flsToRemove);
          result.details.add(
            'REMOVE: ' +
              fieldApiName +
              ' | ' +
              permSetName +
              ' (Profile "' +
              profileName +
              '" no longer has FLS)'
          );
        }
      }

      if (!flsToInsert.isEmpty()) {
        Database.SaveResult[] insertResults = Database.insert(
          flsToInsert,
          false
        );
        for (Database.SaveResult sr : insertResults) {
          if (sr.isSuccess()) {
            result.flsAdded++;
          } else {
            result.errors.add(
              'ADD ERROR (' +
                fieldApiName +
                '): ' +
                sr.getErrors()[0].getMessage()
            );
          }
        }
      }

      if (!flsToUpdate.isEmpty()) {
        Database.SaveResult[] updateResults = Database.update(
          flsToUpdate,
          false
        );
        for (Database.SaveResult sr : updateResults) {
          if (sr.isSuccess()) {
            result.flsUpdated++;
          } else {
            result.errors.add(
              'UPDATE ERROR (' +
                fieldApiName +
                '): ' +
                sr.getErrors()[0].getMessage()
            );
          }
        }
      }

      if (!flsToDelete.isEmpty()) {
        Database.DeleteResult[] deleteResults = Database.delete(
          flsToDelete,
          false
        );
        for (Database.DeleteResult dr : deleteResults) {
          if (dr.isSuccess()) {
            result.flsRemoved++;
          } else {
            result.errors.add(
              'REMOVE ERROR (' +
                fieldApiName +
                '): ' +
                dr.getErrors()[0].getMessage()
            );
          }
        }
      }

      result.fieldsProcessed++;
    } catch (Exception e) {
      result.errors.add(
        'Error processing ' + fieldApiName + ': ' + e.getMessage()
      );
    }
  }
}
