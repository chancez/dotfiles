---
name: review-loop
description: "Review another agent's branch in rounds until its gr threads are resolved: run code review, file findings in gr, hand them to the implementing agent over agora, verify its fixes, resolve or reopen threads, and review again. Use when asked to run a review loop, to review an agent's work and have it fix the findings, or to keep reviewing a branch until the issues are fixed. For a one-off review with no hand-off, use gr-review alone."
argument-hint: "[branch] [agora thread or implementer member] [focus]"
---

# review-loop: review until fixed

You are the reviewer. Another agent, the implementer, wrote the change and fixes what you find. You
review in rounds: find problems, file them in gr, hand them over through agora, check the fixes, and
review again. You never edit the change yourself.

The user started this loop by invoking this skill. So a wake from the implementer on the feature's
agora thread is the next step of the loop, not new work. Carry on with it without asking. That covers
the loop only: reviewing, gr comments and resolutions, and agora posts on this one thread. It does not
cover editing code, pushing, or posting to GitHub.

## Setup, once

1. **Find the change.** The branch is the argument, else the current branch. Find its base: the PR
   base from `gh pr view <branch> --json baseRefName` when a PR exists, else the branch it was cut from.
   Ask the user when you cannot tell, because a wrong base reviews the wrong commits. Pass it to gr
   as `--base` the first time.
2. **Find the implementer.** `agora claims` and `agora threads` show the thread claimed for this work
   and the member holding it. The argument may name either. Ask the user when you are not sure: a post
   to the wrong member wakes the wrong agent.
3. **Say what you are doing**: `agora join --description "reviewing <branch> for <member>"`.
4. **Note the user's instructions.** A focus they gave applies to every round.

Read the user's and repository's instructions (CLAUDE.md, AGENTS.md and their local variants) for
review skills or rules that apply. Run every review skill they route review or security review to,
alongside `code-review`.

## A round

Up to 5 rounds. Round 1 reviews the whole change. Later rounds review the whole change again, because a
fix can break code that was fine, but look hardest at the commits added since the last round.

1. **Review.** Run the `code-review` skill at `medium` on the branch, plus the repository's review
   skills from Setup. Do not pass `--comment` or `--fix`. Their findings are your raw material, not
   your report.
2. **Filter.** Drop a finding that is already an open or addressed thread, or that the implementer
   declined with a reason you accepted. Merge findings that share a root cause into one.
3. **File in gr** with the `gr-review` skill, as `GR_AUTHOR="Claude Reviewer"`. Comment on the lines
   each problem is on. In each comment, give the failure scenario and a concrete fix. When fixing it
   would change the design, a public API, a schema or the change's scope, say so in the comment, so
   the implementer knows to take it to the user.
4. **Submit.** `--request-changes` when you filed anything. When you filed nothing and no threads
   are open or addressed, `--approve` and go to Finish.
5. **Hand off.** Post to the feature's agora thread and name the implementer, which is what wakes it:

   ```bash
   agora post <thread> "<member>: review round <n> on gr change <id>: <k> new threads. Address them, then reply here naming <your member name>."
   ```

   Then end your turn and tell the user what is waiting on the implementer. Do not poll or run
   `agora watch`: the reply wakes you. Tell the user that the implementer session needs the
   `address-review-loop` skill invoked to act on it, in case it has not been.

## When the implementer replies

`agora read --thread <thread> --advance`, then go through every thread that is not resolved:
`gr threads --unresolved --json`.

- **Addressed**: check the fix in its commit (`git show <sha>`) and in the code at the branch head. If
  it does what the thread asked, `gr resolve <ref>`. If it does not, reply with what is still wrong
  (`gr reply <ref> -m "..."`). Replying reopens the thread.
- **Open, with a reason for not fixing**: if the reason holds, resolve the thread with a short reply
  saying so. If it does not, reply with why and leave it open.
- **Open, starting "Needs user input:"**: the implementer has taken it to the user. Leave it alone,
  and leave it out of the next hand-off.
- **Open, with no reply from the implementer**: it was missed. Name it in the next hand-off.

Then start the next round.

## Finish

Stop when one of these holds:

- No threads are open or addressed, and the latest round found nothing new.
- Every open thread needs the user's input.
- Round 5 is done.

Post a final message to the agora thread, naming the implementer, saying the loop has stopped and why.
Then report to the user: how many rounds ran, what was resolved, and each open thread with its ref and
the decision it needs from them. Release nothing: the claim on the feature belongs to the implementer.

If the implementer wakes you later, for example after the user settled a "Needs user input:" thread,
check those threads as above and run one more round. That round may go past round 5, since the user
started it by answering.
