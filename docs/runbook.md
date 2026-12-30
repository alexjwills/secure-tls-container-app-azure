# Runbook: the app is failing

For the alert `alert-failed-requests-tf`, or someone saying the site is down.

**Send a first message within 5 minutes,** even if it only says "looking".

1. **Look from outside.** `curl -sS -o /dev/null -w '%{http_code} %{time_total}\n' https://app.ajwportfolio.uk/`
2. **Read the code.**

   | Result | Where the trouble is |
   | --- | --- |
   | A Cloudflare page with a 52x and a Ray ID | between Cloudflare and Azure. 522 can't connect, 524 too slow, 526 certificate |
   | A plain 500 | the app answered and broke |
   | 503 on `/visits` only | the database |
   | 404 on `/visits` only | the database is switched off on purpose |
   | 200 | it may be over. Check the times on the alert before changing anything |

3. **Did a release go out in the last hour?** Check the last pipeline run. If yes, roll back now and investigate afterwards.

4. **Tell people not to merge,** then roll back. List the revisions, newest last:

       az containerapp revision list --name ca-secure-app-tf --resource-group rg-secure-app-tf --all \
         --query "sort_by([],&properties.createdTime)[].{Name:name,Created:properties.createdTime,Traffic:properties.trafficWeight,Image:properties.template.containers[0].image}" -o table

   Copy the last good one. This makes a new revision with the old image and settings:

       az containerapp revision copy --name ca-secure-app-tf --resource-group rg-secure-app-tf --from-revision <last good revision>

   If that fails, put the old image back by its digest:

       az containerapp update --name ca-secure-app-tf --resource-group rg-secure-app-tf --image <image from the list>

5. **Confirm from outside.** Repeat step 1, or run `scripts/watch-app.sh` and wait for a steady run of 200s. The alert takes about 10 minutes longer to close.
6. **Revert the pull request straight away.** Any other merge would release the bad version again. It's finished when the plan on `main` says `No changes`. The pull request's own plan doesn't count, because it uses the image that's already running.
7. **Find the cause.** In Log Analytics, for the bad revision:

       ContainerAppConsoleLogs_CL
       | where TimeGenerated > ago(1h)
       | where RevisionName_s == "<bad revision>"
       | where Log_s contains "Error:"
       | summarize Times = count() by Log_s

   If the app logged nothing, it may never have had the request. Look in `ContainerAppSystemLogs_CL` for replicas starting and stopping.

**Get help if** it isn't fixed in 20 minutes, data might be lost, or it could be a security problem.