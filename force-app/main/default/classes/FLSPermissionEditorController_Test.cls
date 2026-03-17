@isTest
private class FLSPermissionEditorController_Test {
    
    @isTest
    static void testGetFieldPermissionsWithInvalidFormat() {
        Test.startTest();
        try {
            FLSPermissionEditorController.getFieldPermissions('InvalidFormat');
            System.assert(false, 'Should have thrown exception');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Invalid field API name format'), 'Wrong error message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testGetFieldPermissionsWithValidFormat() {
        Test.startTest();
        List<FLSPermissionEditorController.PermissionData> result = 
            FLSPermissionEditorController.getFieldPermissions('Account.Name');
        Test.stopTest();
        
        System.assertNotEquals(null, result, 'Result should not be null');
    }
    
    @isTest
    static void testGetFieldPermissionsEmpty() {
        Test.startTest();
        List<FLSPermissionEditorController.PermissionData> result = 
            FLSPermissionEditorController.getFieldPermissions('Account.NonExistentField__c');
        Test.stopTest();
        
        System.assertEquals(0, result.size(), 'Should return empty list for non-existent field');
    }
    
    @isTest
    static void testUpdateFieldPermissionsNull() {
        Test.startTest();
        try {
            FLSPermissionEditorController.updateFieldPermissions(null);
            System.assert(false, 'Should have thrown exception');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('No permissions provided'), 'Wrong error message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testUpdateFieldPermissionsEmpty() {
        Test.startTest();
        try {
            FLSPermissionEditorController.updateFieldPermissions(new List<FLSPermissionEditorController.PermissionData>());
            System.assert(false, 'Should have thrown exception');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('No permissions provided'), 'Wrong error message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testPermissionDataClass() {
        FLSPermissionEditorController.PermissionData pd = new FLSPermissionEditorController.PermissionData();
        pd.permissionSetId = 'test123';
        pd.permissionSetName = 'Test PermSet';
        pd.canRead = true;
        pd.canEdit = false;
        pd.fieldPermissionId = 'fp123';
        
        System.assertEquals('test123', pd.permissionSetId);
        System.assertEquals('Test PermSet', pd.permissionSetName);
        System.assertEquals(true, pd.canRead);
        System.assertEquals(false, pd.canEdit);
        System.assertEquals('fp123', pd.fieldPermissionId);
    }
}
