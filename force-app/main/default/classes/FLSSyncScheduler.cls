public with sharing class FLSSyncScheduler implements Schedulable {
    
    public void execute(SchedulableContext sc) {
        FLSSyncService service = new FLSSyncService();
        FLSSyncService.FLSSyncResult result = service.syncAllFields();
        
        if (result.getTotalSynced() > 0 || !result.errors.isEmpty()) {
            logResult(result);
        }
    }
    
    private void logResult(FLSSyncService.FLSSyncResult result) {
        System.debug('=== FLS Sync Scheduled Job Results ===');
        System.debug('Fields Processed: ' + result.fieldsProcessed);
        System.debug('FLS Added: ' + result.flsAdded);
        System.debug('FLS Updated: ' + result.flsUpdated);
        System.debug('FLS Removed: ' + result.flsRemoved);
        System.debug('Skipped: ' + result.skipped);
        
        if (!result.errors.isEmpty()) {
            System.debug('Errors:');
            for (String err : result.errors) {
                System.debug('  - ' + err);
            }
        }
    }
    
    public static void scheduleEvery5Minutes() {
        String jobPrefix = 'FLS_Sync_';
        
        for (Integer i = 0; i < 12; i++) {
            Integer minute = i * 5;
            String cronExp = '0 ' + minute + ' * * * ?';
            String jobName = jobPrefix + String.valueOf(minute).leftPad(2, '0');
            
            List<CronTrigger> existingJobs = [
                SELECT Id FROM CronTrigger 
                WHERE CronJobDetail.Name = :jobName
                LIMIT 1
            ];
            
            if (existingJobs.isEmpty()) {
                System.schedule(jobName, cronExp, new FLSSyncScheduler());
                System.debug('Scheduled: ' + jobName + ' with cron: ' + cronExp);
            } else {
                System.debug('Job already exists: ' + jobName);
            }
        }
    }
    
    public static void scheduleEvery15Minutes() {
        String jobPrefix = 'FLS_Sync_';
        
        for (Integer i = 0; i < 4; i++) {
            Integer minute = i * 15;
            String cronExp = '0 ' + minute + ' * * * ?';
            String jobName = jobPrefix + String.valueOf(minute).leftPad(2, '0');
            
            List<CronTrigger> existingJobs = [
                SELECT Id FROM CronTrigger 
                WHERE CronJobDetail.Name = :jobName
                LIMIT 1
            ];
            
            if (existingJobs.isEmpty()) {
                System.schedule(jobName, cronExp, new FLSSyncScheduler());
                System.debug('Scheduled: ' + jobName + ' with cron: ' + cronExp);
            } else {
                System.debug('Job already exists: ' + jobName);
            }
        }
    }
    
    public static void scheduleHourly() {
        String jobName = 'FLS_Sync_Hourly';
        String cronExp = '0 0 * * * ?';
        
        List<CronTrigger> existingJobs = [
            SELECT Id FROM CronTrigger 
            WHERE CronJobDetail.Name = :jobName
            LIMIT 1
        ];
        
        if (existingJobs.isEmpty()) {
            System.schedule(jobName, cronExp, new FLSSyncScheduler());
            System.debug('Scheduled: ' + jobName);
        } else {
            System.debug('Job already exists: ' + jobName);
        }
    }
    
    public static void scheduleDaily(Integer hour) {
        String jobName = 'FLS_Sync_Daily';
        String cronExp = '0 0 ' + hour + ' * * ?';
        
        List<CronTrigger> existingJobs = [
            SELECT Id FROM CronTrigger 
            WHERE CronJobDetail.Name = :jobName
            LIMIT 1
        ];
        
        if (existingJobs.isEmpty()) {
            System.schedule(jobName, cronExp, new FLSSyncScheduler());
            System.debug('Scheduled: ' + jobName + ' at hour ' + hour);
        } else {
            System.debug('Job already exists: ' + jobName);
        }
    }
    
    public static void unscheduleAll() {
        List<CronTrigger> jobs = [
            SELECT Id, CronJobDetail.Name 
            FROM CronTrigger 
            WHERE CronJobDetail.Name LIKE 'FLS_Sync_%'
        ];
        
        for (CronTrigger job : jobs) {
            System.abortJob(job.Id);
            System.debug('Aborted: ' + job.CronJobDetail.Name);
        }
        
        System.debug('Unscheduled ' + jobs.size() + ' FLS Sync jobs');
    }
    
    public static List<Map<String, String>> getScheduledJobs() {
        List<Map<String, String>> jobList = new List<Map<String, String>>();
        
        List<CronTrigger> jobs = [
            SELECT Id, CronJobDetail.Name, CronExpression, NextFireTime, State
            FROM CronTrigger 
            WHERE CronJobDetail.Name LIKE 'FLS_Sync_%'
            ORDER BY CronJobDetail.Name
        ];
        
        for (CronTrigger job : jobs) {
            Map<String, String> jobInfo = new Map<String, String>();
            jobInfo.put('name', job.CronJobDetail.Name);
            jobInfo.put('cronExpression', job.CronExpression);
            jobInfo.put('nextFireTime', String.valueOf(job.NextFireTime));
            jobInfo.put('state', job.State);
            jobList.add(jobInfo);
        }
        
        return jobList;
    }
}
