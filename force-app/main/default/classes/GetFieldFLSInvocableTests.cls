@isTest
public with sharing class GetFieldFLSInvocableTests {
	@isTest
	public static void check_1() {
		// Run as user who should have Permissions (Just get Admin Profile)

		User u = [SELECT Id FROM User WHERE Profile.Name = 'System Administrator' AND IsActive = TRUE LIMIT 1];

		GetFieldFLSInvocable.Output o;
		GetFieldFLSInvocable.Input i = new GetFieldFLSInvocable.Input();
		i.objectName = 'Case';
		i.fieldName = 'Magic_Transit_Customer__c';

		System.runAs(u) {
			o = GetFieldFLSInvocable.calculateFLS(new List<GetFieldFLSInvocable.Input>{ i })[0];

			Schema.DescribeFieldResult field = Schema.sObjectType.Case.fields.Magic_Transit_Customer__c;

			Assert.areEqual(field.isAccessible(), o.canRead);
			Assert.areEqual(field.isUpdateable(), o.canEdit);
		}
	}

	@isTest
	public static void check_2() {
		// Run as user who should not have Permissions (Just get Customer Support Community User)
		Account testAcc = TestDataFactory_SFSC.generateAccount(true);
		Contact testCon = TestDataFactory_SFSC.generateContact(true, testAcc.Id);
		String pid =[SELECT Id from Profile WHERE Name =: Label.Community_User_Profile ORDER BY CreatedDate DESC].Id;
		User testUser = New User();
		testUser.Username = 'test@test.com';
		testUser.LastName = 'test';
		testUser.Email = 'test@test.com';
		testUser.Phone = '1234';
		testUser.MobilePhone = '1234';
		testUser.Fax = '1234';
		testUser.CommunityNickname = 'test';
		testUser.TimeZoneSidKey = 'America/Los_Angeles';
		testUser.LocaleSidKey = 'en_US';
		testUser.EmailEncodingKey = 'UTF-8';
		testUser.ProfileId = pid;
		testUser.LanguageLocaleKey = 'en_US';
		testUser.FederationIdentifier = '124324201';
		testUser.CompanyName = 'test';
		testUser.ContactId = testCon.Id;
		testUser.Alias = 'testUs';

		insert testUser;

		GetFieldFLSInvocable.Output o;
		GetFieldFLSInvocable.Input i = new GetFieldFLSInvocable.Input();
		i.objectName = 'Case';
		i.fieldName = 'Magic_Transit_Customer__c';

		System.runAs(testUser) {
			o = GetFieldFLSInvocable.calculateFLS(new List<GetFieldFLSInvocable.Input>{ i })[0];

			Schema.DescribeFieldResult field = Schema.sObjectType.Case.fields.Magic_Transit_Customer__c;

			Assert.areEqual(field.isAccessible(), o.canRead);
			Assert.areEqual(field.isUpdateable(), o.canEdit);
		}
	}

	@isTest
	public static void unsupportedObject() {
		// Run as user who should not have Permissions (Just get Customer Support Community User)

		GetFieldFLSInvocable.Input i = new GetFieldFLSInvocable.Input();
		i.objectName = 'Case';
		i.fieldName = 'Subject';

		String exceptionMessage;
		try {
			GetFieldFLSInvocable.calculateFLS(new List<GetFieldFLSInvocable.Input>{ i });
		} catch (Exception e) {
			exceptionMessage = e.getMessage();
		}

		Assert.areEqual('Field is not supported: Case.Subject', exceptionMessage);
	}
}