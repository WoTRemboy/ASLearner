# Coordination between ASLearner teams

The [primary chat](START.md) maintains one assignment list per change. Each team chooses how to deliver its part within the agreed scope. Product decisions stay with the product owner. QA and review report independently.

## Reuse subagents

Before delegating, the orchestrator checks the agents available in the current chat. Prefer a specialist who knows the work and can take the assignment under the current instructions.

1. Check the agent's role, current assignment and independence. When the runtime provides these tools, use `list_agents` to find candidates, `send_message` to update ongoing work and `followup_task` to resume a suitable idle agent.
2. Use `spawn_agent` only when no suitable agent is available, independent tasks need the same specialist in parallel or a review requires fresh context. Keep the three-agent limit and the same ownership rules for both new and returning agents. An independent reviewer must have authored neither the change nor its tests.
3. For each new assignment, issue a unique ID and send the current brief from [Agree before writing](#agree-before-writing). Confirm the revision, scope and allowed writes before work starts. Check reservations for the new assignment. Conversation history cannot extend write access.
4. Record decisions, evidence and unresolved issues in the authorised project record. Agent availability and conversation history can change between sessions. If a previous agent is unavailable, brief its replacement from that record and the current revision.

## Agree before writing

For each assignment record a unique ID, lead and editor, base commit or document revision, acceptance IDs, input versions, allowed writes, recipients, expected evidence and integration owner. Name one editor for each shared resource. Give each contract a stable topic and a positive revision. Name one producer per topic. Record a change of producer and the current revision with all consumers before resuming.

- Start independent work together. Count each active specialist against the three available subagent slots. Schedule dependent work after its inputs are confirmed. Retain a slot for review when needed.
- Readers can work in parallel. Give each Git writer a separate linked checkout and disjoint paths, including manifests, generated outputs and tests. Assign one editor to shared integration files. Use one writer total if sharing a checkout.
- Map external resources to stable keys before work starts. Use one key for all aliases of a component. Reserve a parent when editing a whole section. For a Notion page and its child pages, list every affected page ID. Branches do not isolate external state.
- Use the local tool below for cooperating writers. For independent clones, unsupported layouts or an inaccessible store, have one orchestrator reconcile the active assignments and sequence shared writes. Do not silently create a second register. If ownership is uncertain, pause the affected edits.

## Exchange a result

1. Send the producer, recipient, task, topic, revision, output reference, checks, open risks and requested action. A peer can request clarification or a new revision. Use direct messages when the runtime supports them, a shared local inbox or a relay through the primary chat. Report decisions to the primary chat in every case.
2. The recipient checks the artifact and acknowledges the exact revision. Read-only participants can exchange direct runtime messages. They ask the orchestrator to handle any local register writes or to relay messages when direct communication is unavailable. Receipt alone grants no write access, publication permission or product approval. Keep review outcomes and durable decisions in the authorised project record.
3. A changed output needs a higher revision. Notify every affected recipient. Mark dependent checks stale, reconcile assumptions and retest before integration. Ignore identical deliveries. Resolve divergent content at the same revision with the producer.
4. On overlap, an unexpected external edit or an incompatible contract, preserve both versions and stop only affected writes. Send the conflicting keys, owners, base and evidence to the orchestrator. It selects one editor, resolves order and consults the product owner for scope changes. Re-read the target before writing. Never overwrite another editor's changes.
5. Integrate prerequisites first. Test the combined revision against the agreed criteria. A fresh reviewer inspects the complete diff and QA evidence. Return defects to the editor and recheck the corrected revision. Follow [integration rules](../../AGENTS.md#branches-and-integration) before publication.

## Local coordination tool

Run from a checkout root with Git and Python 3.9 or later. The [tool](../../Tools/Team/coordinate.py) uses the standard library. It keeps an ignored SQLite file under `.aslearner-team/` in the main checkout of this clone. Linked worktrees share it. It is a cooperative register. It cannot prevent direct edits, authenticate participants, contact a service or wake an agent. Keep sensitive data, private links and credentials out of the register.

Use literal repository paths such as `git:Docs/Team`, logical keys such as `figma:aslearner/identity/tutor` and `contract:practice/skip`, `jira:KAN-93` or `notion:` followed by the page UUID. Keys are case-insensitive after the lowercase prefix. Use the contract path as the topic without the prefix. Keep assignment IDs identical, including case. A claim is all-or-nothing. It includes any descendants and adds an exclusive checkout reservation for Git writes. Reserve the whole write set together.

The following example uses fictional revisions. The editor runs the claim and send commands. The recipient runs inbox and ack after checking the output. Set `coord` in each shell. Substitute the returned ticket for `TICKET` when releasing.

```sh
coord=Tools/Team/coordinate.py
python3 -B "$coord" list
python3 -B "$coord" claim KAN-93.illustrator.1 figma:aslearner/identity/tutor contract:tutor/poses
# After the authorised edit, verify the saved component and share the result.
python3 -B "$coord" send KAN-93.illustrator.1 KAN-94.ux.1 tutor/poses 2 'Tutor pose set v2 ready for layout review. RSL review pending.'
python3 -B "$coord" inbox KAN-94.ux.1
python3 -B "$coord" ack KAN-93.illustrator.1 KAN-94.ux.1 tutor/poses 2
python3 -B "$coord" release KAN-93.illustrator.1 TICKET
```

The `list` and `inbox` commands only read the local state. Check the inbox at task start, before consuming a dependency and before integration. Each sender, recipient and topic retains only its latest message. A new revision clears the previous acknowledgement. Check the same inbox for receipt. Reservations persist until explicitly released. After saving and verifying the work, release the matching ticket. For an interrupted task, inspect `list`, verify the previous writer has stopped and preserve unfinished work before arranging release with the orchestrator. On any command failure, resolve the cause before the affected write.

Run `python3 -B -m unittest discover -s Tools/Team -v` to check the protocol in temporary directories.

## Example · The teaching mascot

The existing design lead coordinates the [design outcome](Design.md#working-across-teams). After KAN-89, Product and UX can explore the name in KAN-90 while Art develops the character in KAN-91. The owner decides the name and character direction. KAN-92 uses both decisions for the logo. KAN-93 can start on approved character poses as soon as KAN-91 is accepted.

Art sends the pose revision to UX for KAN-94 and KAN-95. UX uses instances on separate frames. If a hand shape needs correction, UX asks Art for a revised master and checks the affected instances again. Unrelated logo work continues. KAN-96 brings together KAN-92, KAN-94, KAN-95 and KAN-23. A qualified human reviewer must validate RSL demonstrations. A layout check cannot establish sign accuracy.
