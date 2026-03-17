public with sharing class FLSPermissionEditorController {
    
    public class PermissionData {
        @AuraEnabled public String permissionSetId { get; set; }
        @AuraEnabled public String permissionSetName { get; set; }
        @AuraEnabled public String profileLabel { get; set; }
        @AuraEnabled public Boolean canRead { get; set; }
        @AuraEnabled public Boolean canEdit { get; set; }
        @AuraEnabled public String fieldPermissionId { get; set; }
        @AuraEnabled public String fieldApiName { get; set; }
    }
    
    @AuraEnabled(cacheable=false)
    public static List<PermissionData> getFieldPermissions(String fieldApiName) {
        List<PermissionData> result = new List<PermissionData>();
        
        if (String.isBlank(fieldApiName) || !fieldApiName.contains('.')) {
            throw new AuraHandledException('Invalid field API name format. Expected: ObjectName.FieldName');
        }
        
        String[] parts = fieldApiName.split('\\.');
        String objectName = parts[0];
        
        List<Profile_PermissionSet_Mapping__mdt> mappings = [
            SELECT Profile_Name__c, Permission_Set_Name__c, Label
            FROM Profile_PermissionSet_Mapping__mdt
            WHERE Profile_Name__c != null AND Permission_Set_Name__c != null
        ];
        
        if (mappings.isEmpty()) {
            throw new AuraHandledException('No mappings found in Profile_PermissionSet_Mapping__mdt');
        }
        
        Set<String> targetPermSetNames = new Set<String>();
        Map<String, String> permSetToProfileLabelMap = new Map<String, String>();
        for (Profile_PermissionSet_Mapping__mdt mapping : mappings) {
            targetPermSetNames.add(mapping.Permission_Set_Name__c);
            permSetToProfileLabelMap.put(mapping.Permission_Set_Name__c, mapping.Label);
        }
        
        List<PermissionSet> permSets = [
            SELECT Id, Name, Label
            FROM PermissionSet
            WHERE Name IN :targetPermSetNames
            AND IsOwnedByProfile = false
            ORDER BY Label
        ];
        
        Set<Id> permSetIds = new Set<Id>();
        Map<Id, String> permSetIdToNameMap = new Map<Id, String>();
        for (PermissionSet ps : permSets) {
            permSetIds.add(ps.Id);
            permSetIdToNameMap.put(ps.Id, ps.Name);
        }
        
        Map<Id, FieldPermissions> existingPermSetFLSMap = new Map<Id, FieldPermissions>();
        if (!permSetIds.isEmpty()) {
            for (FieldPermissions fp : [
                SELECT Id, ParentId, PermissionsRead, PermissionsEdit
                FROM FieldPermissions
                WHERE Field = :fieldApiName
                AND ParentId IN :permSetIds
            ]) {
                existingPermSetFLSMap.put(fp.ParentId, fp);
            }
        }
        
        for (PermissionSet ps : permSets) {
            PermissionData pd = new PermissionData();
            pd.permissionSetId = ps.Id;
            pd.permissionSetName = ps.Label;
            pd.profileLabel = permSetToProfileLabelMap.get(ps.Name);
            
            if (existingPermSetFLSMap.containsKey(ps.Id)) {
                FieldPermissions fp = existingPermSetFLSMap.get(ps.Id);
                pd.fieldPermissionId = fp.Id;
                pd.canRead = fp.PermissionsRead;
                pd.canEdit = fp.PermissionsEdit;
            } else {
                pd.fieldPermissionId = null;
                pd.canRead = false;
                pd.canEdit = false;
            }
            
            result.add(pd);
        }
        
        return result;
    }
    
    @AuraEnabled
    public static void updateFieldPermissions(List<PermissionData> permissions) {
        if (permissions == null || permissions.isEmpty()) {
            throw new AuraHandledException('No permissions provided to update');
        }
        
        List<FieldPermissions> flsToUpdate = new List<FieldPermissions>();
        List<FieldPermissions> flsToInsert = new List<FieldPermissions>();
        List<FieldPermissions> flsToDelete = new List<FieldPermissions>();
        
        for (PermissionData pd : permissions) {
            if (String.isNotBlank(pd.fieldPermissionId)) {
                if (!pd.canRead && !pd.canEdit) {
                    flsToDelete.add(new FieldPermissions(Id = pd.fieldPermissionId));
                } else {
                    FieldPermissions fp = new FieldPermissions(
                        Id = pd.fieldPermissionId,
                        PermissionsRead = pd.canRead,
                        PermissionsEdit = pd.canEdit
                    );
                    flsToUpdate.add(fp);
                }
            } else {
                if (pd.canRead || pd.canEdit) {
                    String[] parts = pd.fieldApiName.split('\\.');
                    String objectName = parts[0];
                    
                    FieldPermissions fp = new FieldPermissions(
                        ParentId = pd.permissionSetId,
                        SobjectType = objectName,
                        Field = pd.fieldApiName,
                        PermissionsRead = pd.canRead,
                        PermissionsEdit = pd.canEdit
                    );
                    flsToInsert.add(fp);
                }
            }
        }
        
        try {
            if (!flsToInsert.isEmpty()) {
                insert flsToInsert;
            }
            if (!flsToUpdate.isEmpty()) {
                update flsToUpdate;
            }
            if (!flsToDelete.isEmpty()) {
                delete flsToDelete;
            }
        } catch (Exception e) {
            throw new AuraHandledException('Error updating permissions: ' + e.getMessage());
        }
    }
    
    @AuraEnabled(cacheable=true)
    public static Boolean hasFlsSyncAccess() {
        String currentUsername = UserInfo.getUserName();
        String currentEmail = UserInfo.getUserEmail();
        
        // First check for exact match (username or email)
        List<Profile_PermissionSet_Mapping__mdt> exactMatch = [
            SELECT Id
            FROM Profile_PermissionSet_Mapping__mdt
            WHERE Admin_Email__c = :currentUsername OR Admin_Email__c = :currentEmail
            LIMIT 1
        ];
        
        if (!exactMatch.isEmpty()) {
            return true;
        }
        
        // Check for comma-separated list containing current username or email
        List<Profile_PermissionSet_Mapping__mdt> allAdmins = [
            SELECT Admin_Email__c
            FROM Profile_PermissionSet_Mapping__mdt
            WHERE Admin_Email__c != null
        ];
        
        for (Profile_PermissionSet_Mapping__mdt admin : allAdmins) {
            if (String.isNotBlank(admin.Admin_Email__c)) {
                List<String> emails = admin.Admin_Email__c.split(',');
                for (String email : emails) {
                    String trimmedEmail = email.trim();
                    if (trimmedEmail.equalsIgnoreCase(currentUsername) || 
                        trimmedEmail.equalsIgnoreCase(currentEmail)) {
                        return true;
                    }
                }
            }
        }
        
        return false;
    }
}
