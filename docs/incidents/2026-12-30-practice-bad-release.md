# Incident review: practice bad release

**Date:** 30th December 2026

**Impact:** the home page returned 500 for 6 minutes. This was a practice incident with a fault I released on purpose. All 168 failed requests came from my own monitoring script.

**Status:** resolved, and the pipeline now catches it.

## Timeline

| Time | Event | From the start |
| --- | --- | --- |
| 13:07:00 | First 500, straight after a release | |
| 13:10:41 | The alert fired | 3 min 41 s |
| 13:11:51 | I copied the last good revision by hand | 4 min 51 s |
| 13:13:00 | First 200 | 6 min |
| 13:23:27 | The alert closed | 16 min 27 s |
| About 13:30 | The revert was merged, and the plan on `main` showed no changes | About 23 min |

## Cause

The home page read a setting called `WELCOME_MESSAGE` that didn't exist in Azure. The app's log had `KeyError: 'WELCOME_MESSAGE'` 168 times, matching the failures counted from outside.

The build, both probes and the traffic switch all passed. They only called `/health`, which doesn't use the setting. The pull request's plan showed no changes, because it plans with the image that's already running.

## What helped

- A script was requesting the page every two seconds during the release and showed the first error straight away.
- The good revision had been written down before the release.
- That morning I'd found the app wasn't keeping old revisions, and fixed it. Without that, the rollback would have failed.

## What got in the way

- More than half of the outage was spent waiting for the alert. Azure has to collect the metric, and the rule checks once a minute.
- The runbook's rollback step was hard to follow under pressure.
- No message went out in the first five minutes.

## Actions

| Action | Status |
| --- | --- |
| Load the home page in the build, as well as `/health` | Done. The same fault now fails the build |
| Correct the runbook: a clearer list, a backup command, stop other merges first | Done |
| Return a 404, not a 503, when the database is switched off on purpose | Done |
