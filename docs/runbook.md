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
   | 200 | it may be over. Check the times on the alert before changing anything |

3. **Did a release go out in the last hour?** Check the last pipeline run. If yes, roll back now and investigate afterwards.
4. **Roll back.** List the revisions, then copy the last good one:

       az containerapp revision list --name ca-secure-app-tf --resource-group rg-secure-app-tf --all -o table
       az containerapp revision copy --name ca-secure-app-tf --resource-group rg-secure-app-tf --from-revision <last good revision>

5. **Confirm from outside.** Repeat step 1.
6. **Revert the pull request straight away.** Merge nothing else first. The next run on `main` would release the bad version again.
7. **No release?** `az containerapp logs show --name ca-secure-app-tf --resource-group rg-secure-app-tf --type system --tail 50`, then the same with `--type console`.

**Get help if** it isn't fixed in 20 minutes, data might be lost, or it could be a security problem.