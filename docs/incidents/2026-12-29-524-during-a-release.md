# Incident review: a 524 during a release

**Date:** 29th December 2026

**Impact:** one request to the home page failed. I saw no other failures.

**Status:** reproduced on 30th December. The fix is tested and left off by choice.

## Timeline

| Time | Event |
| --- | --- |
| 13:57:04 | A release created a new revision. The old one had scaled to zero and still had all the traffic |
| 13:57:49 | Azure scheduled a replica for the old revision |
| 13:58:10 | Traffic moved to the new revision |
| 13:58:11 | Azure began deactivating the old revision |
| 13:58:31 | The old revision's container started |

I opened the home page straight after the release and got a 524. The next request answered at once.

## Cause

The evidence points to the request reaching the old revision while it was scaled to zero. Azure started a replica to answer it, then retired that revision before the replica was ready.

The next day I recreated the conditions. One request, sent into the same gap, got a 524 after 125 seconds. With one replica kept awake, the old revision answered the same request in 0.18 seconds.

## What helped

- System logs were already being collected.
- I checked whether the fault was still happening before I changed anything.

## What got in the way

- Nothing reported the failure. I found it by looking.
- Azure's request metric didn't record it. For the same 20 minutes it counted four of my five requests, and the missing one was the failure.

## Actions

| Action | Status |
| --- | --- |
| Alert on failed requests | Done |
| Runbook for a failing app | Done |
| Test the release with one replica kept awake | Done. Left at zero, because nobody depends on this app |
| Check the site from outside Azure | Not done. It's the only one of these that would have caught this failure |
