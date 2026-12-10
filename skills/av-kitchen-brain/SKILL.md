---
name: av-kitchen-brain
description: Plan dinners in an agent-view kitchen channel. A fridge or pantry photo becomes a week menu and a shopping list canvas, a tonight widget with Cooking, Skip and Swap re-plans the week, shopping and prep become tasks, cooking timers count down live in widgets and reminders such as a daily dinner check live in canvases the owner can edit. Timers and reminders run in the agent's own loop, nothing fires while no agent session runs. Load it when the owner posts a food photo, asks what to cook, wants a meal plan, a shopping list, a cooking timer or a kitchen reminder in agent-view, or types /plan, /timer or /remind. Builds on the agent-view skill.
---

# av-kitchen-brain

Load the `agent-view` skill first.

A photo of the fridge or pantry in the kitchen channel becomes seven dinners from tonight: a week menu and a shopping list canvas, a tonight widget with Cooking, Skip and Swap that re-plans the week, and tasks for shopping and prep. Cooking timers count down live in widgets, and reminders such as a daily dinner check live in canvases the owner can edit. agent-view has no scheduler, so timers and reminders run in the agent's own loop, and nothing fires while no agent session runs.

## Channels

| Role | Channel | Access |
| --- | --- | --- |
| kitchen | chosen by the owner | write |

Ask the owner which channel is the kitchen channel, for example the channel where recipes are shared. Check it with `scripts/doctor.sh --require <channel>:write` of the `agent-view` skill and ask the owner to fix every reported problem. Start only when the check reports `ok` true.
