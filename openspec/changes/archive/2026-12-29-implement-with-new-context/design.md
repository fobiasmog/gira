# Design

## Context

Goalner owns the session id (`changes.agent_session_id`). It sets one when an agent comes onto a change and replaces it when exploring restarts. The worker resumes that id when a transcript of it exists, and otherwise creates it with the full instructions. A new id is therefore all it takes to get an empty conversation.

See proposal.md for the motivation.

## Goals / Non-Goals

**Goals:**
- An implement request never sees the conversation before it.
- An interruption never loses the implementing conversation.

**Non-Goals:**
- New sessions for proposing, replying or archiving.
- A session per card.
- Keeping a list of a change's past sessions.

## Decisions

1. **Goalner changes the id when the implement request is taken.** `ChangeRequest#taken_by!` sets a new `agent_session_id` for the kind `implement`, whether or not the agent was already on the change. A request that is already taken is returned by an earlier branch of `take!`, which does not call `taken_by!`, so retries, restarts of the worker and new leases keep the id. The alternative was for the worker to pick an id itself. It holds no state of its own, so it could not find that id again after a crash, and the change page would show the wrong one.

2. **The stint itself goes on.** `agent_taken_at` stays, unlike in a restart of exploring: the agent is on the change since the same time, and nobody else can take the change in between.

3. **Every implement request gets a new session, also a second one.** The checked boxes in `tasks.md`, the cards and the commits hold the progress, and the finishing comment holds what blocked it. One rule is also easier to predict than one that depends on how the last request ended.

4. **The prompt begins with the slash command.** `claude -p` expands a skill only when the prompt starts with its command, and passes the rest of the prompt as its arguments. The prompt is `/openspec-apply-change <change>`, a blank line, then the instructions and request as today. I checked this with Claude Code 2.1.358: the skill was expanded and the model read both the name and the JSON after it. In a repository without the skill, the run went on and the model was told that the command is not installed, so the worker does not check for the skill; its instructions still describe the step.

   Only the prompt that creates the session gets the command. On a resume the skill is already in the conversation, and the "interrupted" note says to carry on.

5. **No "context lost" note for implement requests.** The worker adds that note when a session has no transcript and the stint took requests before, which is now normal for an implement request. If the transcript of an interrupted implement request is really gone, the new session gets the command, the instructions and the "interrupted" note, which are enough to carry on from the workspace.

6. **Instructions.** `instructions.md` says today that one conversation lasts until the release. It will say that implementing starts a new one, that `propose` and `reply` must leave every decision in the OpenSpec files, and that where the skill would pause and ask a person, the agent finishes the request with its questions instead.

## Risks / Trade-offs

- [Something agreed only in the earlier conversation is lost] → The instructions require decisions to be in the files, and the agent still reads the whole thread before every step.
- [The agent reads the code again, which costs tokens once] → A smaller context on every later turn outweighs that on all but tiny changes.
- [The page no longer shows the exploring session's id] → The Log tab of the earlier requests shows it in "Starting session …". The transcript stays on the runner's machine.

## Migration Plan

Deploy the server and restart the workers, in any order. An old worker with the new server starts the new session too, but without the command and with a needless "context lost" note. A new worker with the old server resumes the old session, as today. Implement requests already taken keep their session. Rolling back needs no data change.
