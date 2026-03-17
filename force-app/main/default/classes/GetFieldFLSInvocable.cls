public with sharing class GetFieldFLSInvocable {
	// METHODS FOR INVOCABLE

	@InvocableMethod(label='Get User FLS for Field')
	public static List<Output> calculateFLS(List<Input> flsRequests) {
		List<Output> outputList = new List<Output>();
		for (Input req : flsRequests) {
			Output o = new Output();
			outputList.add(o);

			applySimpleFieldFLS(req.ObjectName, req.FieldName, o);
		}
		return outputList;
	}

	public class Input {
		@InvocableVariable(label='Object API Name')
		public String fieldName;

		@InvocableVariable(label='Field API Name')
		public String objectName;

		public Input() {
		}
	}

	public class Output {
		@InvocableVariable(label='Can Read?')
		public Boolean canEdit = false;

		@InvocableVariable(label='Can Edit?')
		public Boolean canRead = false;

		public Output() {
		}
	}

	public static void applySimpleFieldFLS(String objectName, String fieldName, Output out) {
		String fullyQualifiedFieldName = objectName + '.' + fieldName;

		switch on fullyQualifiedFieldName {
			when 'Case.Magic_Transit_Customer__c' {
				Schema.DescribeFieldResult field = Schema.sObjectType.Case.fields.Magic_Transit_Customer__c;
				out.canRead = field.isAccessible();
				out.canEdit = field.isUpdateable();

			}
			when else {
				// Optionally do non caching Dynamic Schema, to be non limiting.
				throw new UnsupportedFieldException('Field is not supported: ' + fullyQualifiedFieldName);
			}
		}
	}

	public class UnsupportedFieldException extends Exception {
	}
	public class NotFoundException extends Exception {
	}

	/*
	// METHODS RELATED TO CACHING

    // This eventually should be part of a dedicate SchemaCache Class, for system optimizations.
    // But LOE is too high for the ROI currently. At this time, just support the fields required, then come back later.

	public static Map<String, DescribeSObjectResult> objectDescribeCache = new Map<String, DescribeSObjectResult>();

	public static Map<String, Schema.SObjectField> fieldMap = Schema.SObjectType.Case.fields.getMap();
	public static Map<SObjectField, DescribeFieldResult> fieldDescribeCache = new Map<SObjectField, DescribeFieldResult>();

	public static DescribeSObjectResult getObjectDescribe(String apiName) {
		if (!objectDescribeCache.containsKey(apiName)) {
			DescribeSObjectResult obj = Schema.describeSObjects(new List<String>{ apiName });
			if (obj == null) {
				throw new NotFoundException('Cannot get DescribeSObjectResult: ' + objectName);
			}
			objectDescribeCache.put(apiName, obj);
		}

		// Returns null if not found
		return objectDescribeCache.get(apiName);
	}

	public static SObjectField getFieldToken(String objectName, String fieldName) {
		DescribeSObjectResult obj = getObjectDescribe(objectName);

        obj.fields().getMap( SObjectField)

	}

	public static DescribeFieldResult getFieldDescribe(SObjectField fieldToken) {
		if (!fieldDescribeCache.containsKey(fieldToken)) {
			fieldDescribeCache.put(fieldToken, fieldToken.getDescribe());
		}
		return fieldDescribeCache.get(fieldToken);
	}*/
}