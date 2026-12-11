# Auto-assign Code Owner Reviewer

`auto-reviewer.yml` requests **one individual reviewer per owning team** on PRs to `main`.

CODEOWNERS assigns whole teams (e.g. `@mozilla-mobile/fxios-general-owners`), so no specific person
owns the review. This workflow picks one.

## How it works

On `opened`, `reopened`, `synchronize` and `ready_for_review` (drafts and bot PRs are skipped):

1. Reads `.github/CODEOWNERS` from the PR's **base** commit (a PR can't change its own reviewers).
2. Lists the PR's changed files (including the old path of renamed files).
3. Finds each file's owners using GitHub's rules: gitignore-style patterns, **last matching line wins**.
4. For every owning team listed in `TEAM_MEMBERS`:
   - skips the team if one of its members is already requested or has already reviewed;
   - otherwise picks a random member who isn't the PR author.
5. Requests all picked reviewers in one call. If that fails with a 422 (e.g. a stale login), it retries
   one at a time so the others still go through.

The team request from CODEOWNERS stays on the PR, so "Require review from Code Owners" still applies.
Any member's approval satisfies it.

| Situation | Behavior |
|---|---|
| No `.github/CODEOWNERS` | Logs a notice, does nothing |
| No changed file is owned by a configured team | Does nothing |
| Owning team not in `TEAM_MEMBERS` (e.g. `releng`) | Skipped; native team request only |
| Individual owners in CODEOWNERS (e.g. `@nbhasin2`) | Ignored; GitHub already requests them directly |
| Same person qualifies for several teams | Requested once and counts for all of them |
| A team member is already requested or has reviewed | Team skipped; no extra reviewer on later pushes |
| The author replied to review threads on their own PR | Doesn't count as a review; a reviewer is still picked |
| The author is the only member of a team | Team skipped |

## Setup

No secrets are needed. It runs with `GITHUB_TOKEN` (`contents: read`, `pull-requests: write`).

Everyone in `TEAM_MEMBERS` needs write access to the repo, or GitHub rejects the request.

## Maintenance

`TEAM_MEMBERS` in `auto-reviewer.yml` is a hard-coded list, because `GITHUB_TOKEN` can't read org team
membership. When someone joins or leaves a team, update the list to match
`https://github.com/orgs/mozilla-mobile/teams/<team-slug>/members`. To print the current members:

```sh
gh api orgs/mozilla-mobile/teams/fxios-general-owners/members --paginate --jq '.[].login'
```

To give another CODEOWNERS team an individual reviewer, add its slug and members to `TEAM_MEMBERS`.
To leave someone out of rotation (e.g. on leave), remove them from the list.

## Interaction with other workflows

`assign-tech-lead-review.yml` also requests a tech lead on large PRs. Tech leads are members of
`fxios-general-owners`, so if a tech lead is already requested this workflow skips that team.
If this workflow runs first, a large PR can end up with two reviewers: the random member and the
tech lead. That's intended.
