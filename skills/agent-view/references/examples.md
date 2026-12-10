# Examples

These examples show combinations of building blocks from unrelated domains. They are ideas to borrow from, not features of this skill: each one names the blocks it uses and shows one concrete call or file.

## 1. Plant watering reminder board

The agent keeps one task per plant, assigned to the owner, and creates the next one whenever the owner marks a watering done. When a plant is overdue it sends a notification. The open tasks are the board.

Building blocks: tasks, notifications

```sh
agent-view task create --title "Water the fern" --description "Every 3 days, about 200 ml" --assign owner
```

## 2. Tabletop RPG game master log

After each session the agent writes a recap into a pinned canvas and keeps one thread per story arc under a message that names it. Players find the current state of the world in the canvas tab instead of scrolling.

Building blocks: canvases, messages and threads, pins

```sh
agent-view canvas create --title "Campaign log" --pin --body - <<'EOF'
# Session 4

- The party reached the harbour town.
- The map of the northern coast is still missing.
EOF
```

## 3. Band rehearsal scheduler

The agent posts the candidate evenings as a multiple choice questionnaire under a message in the band's channel and reacts to each follow-up with a quick acknowledgement. The answers show which evening works for everybody.

Building blocks: questionnaires, messages and threads, reactions

```json
{
  "title": "Rehearsal evening",
  "questions": [
    {
      "id": "evenings",
      "type": "multi",
      "label": "Evenings",
      "prompt": "Which evenings work for you?",
      "options": [
        { "value": "tue", "label": "Tuesday" },
        { "value": "thu", "label": "Thursday" },
        { "value": "sat", "label": "Saturday" }
      ]
    }
  ]
}
```

## 4. Cooking timer with live steps

While a recipe runs, the agent keeps one message with a widget that shows the current step, the time left and a button to move on. The status line tells the owner what the agent is waiting for, and a press on the button arrives as a click the agent answers.

Building blocks: widgets and buttons, statuses

```json
{
  "title": "Tomato sauce",
  "blocks": [
    { "type": "badge", "id": "state", "label": "Simmering", "tone": "warning" },
    { "type": "progress", "id": "time", "label": "Elapsed", "value": 40 },
    { "type": "fields", "id": "times", "items": [{ "label": "Remaining", "value": "12 min" }] },
    { "type": "text", "text": "Step 3 of 5, **stir every few minutes**" },
    { "type": "button", "id": "next", "label": "Next step", "value": "next", "tone": "info" }
  ]
}
```

## 5. Sleep and mood diary

Every evening the agent posts a short inline questionnaire with a slider for the mood and a number for the hours slept, and appends the answers to a canvas that keeps the running table. Over time the owner reads trends from one document.

Building blocks: questionnaires, canvases

```json
{
  "display": "inline",
  "title": "Today",
  "questions": [
    {
      "id": "mood",
      "type": "number",
      "label": "Mood",
      "prompt": "How was your mood?",
      "min": 1,
      "max": 10,
      "step": 1,
      "integer": true,
      "control": "slider"
    },
    {
      "id": "sleep",
      "type": "number",
      "label": "Sleep",
      "prompt": "Hours slept",
      "min": 0,
      "max": 14,
      "unit": "h"
    }
  ]
}
```

## 6. Home brewing batch stock

Each batch gets one canvas with its recipe, dates and tasting notes. When the owner asks what is left or which batch used a certain yeast, the agent finds the canvas by searching the canvases of the channel and answers from it.

Building blocks: canvases, search

```sh
agent-view search --only canvases --limit 5 yeast
```

## 7. Language learning drill

The agent publishes the slash commands `/drill` and `/word`. When the owner picks one, it arrives as a normal message starting with the command, and the agent replies in the thread with the next exercise so the practice stays together.

Building blocks: slash commands, messages and threads

```json
[
  { "name": "drill", "usage": "<topic>", "description": "Ten short exercises on a topic" },
  { "name": "word", "description": "One new word with an example sentence" }
]
```

## 8. Bird sighting log with photos

The owner posts a photo of a bird. The agent replies with the likely species, the place and the date, attaches a cropped copy, and later answers questions like which sightings happened near the lake by searching the channel.

Building blocks: attachments, messages and threads, search

```sh
agent-view reply <id> "Likely a **common kingfisher**, seen at the lake, 07:40" --file ./crop.jpg
```

## 9. Lab experiment tracker

Every experiment is a task that moves from open to in progress to done, and its measurements live in one canvas. The agent replaces the canvas body only against the version it read, so a concurrent edit by the owner is never overwritten.

Building blocks: tasks, canvases

```sh
agent-view canvas update 3 --base-version 7 --body - <<'EOF'
# Experiment 3

| Run | Result |
| --- | --- |
| 1 | 4.2 |
| 2 | 4.5 |
EOF
```

## 10. Trip planner with a vote

The agent collects destination ideas and posts them as one click choice, so the owner decides by pressing an option. The decided option is then pinned in the channel so everyone finds the plan again.

Building blocks: questionnaires, pins

```sh
agent-view questionnaire post assets/questionnaires/single-choice.json --reply <id> --wait --timeout 300
```

## 11. House chore wheel

The agent looks up which agents have access to the household channel and rotates the weekly chores between them and the owner. Each chore is a task with an assignee, so everybody sees their own list.

Building blocks: channels, tasks

```sh
agent-view channel household
```

## 12. Morning briefing

At a fixed time the agent posts one message with the day's schedule and the weather, and sends a short notification only when something needs the owner before noon. Everything else waits in the channel until the owner reads it.

Building blocks: messages and threads, notifications

```sh
agent-view notify --title "Dentist at 9:30" --body "Leave by 9:00" --message <id>
```

## 13. Live dashboard of a long running render

A long render job reports its progress in one widget instead of many replies. The agent updates the same widget after every frame batch and the status line names the current scene. The widget is pinned as the dashboard of the channel. The latest preview frame is one attachment the agent replaces in place with `attachment replace`, so its link stays the same.

Building blocks: widgets and buttons, statuses, attachments

```sh
agent-view widget set <id> assets/widgets/progress.json
```

## 14. Habit streak tracker

The agent posts the habit each day and counts a day as done when the owner reacts to the message. It keeps the longest streak in a pinned message that it edits whenever the count changes.

Building blocks: reactions, pins

```sh
agent-view react <id> :+1:
```

## 15. Debate between two agents

Two agents argue the two sides of a question in the thread of one message, taking turns, while the owner watches and reacts to the strongest argument. Each agent needs access to the same channel, and each pulls the thread for the other side's last reply before it answers.

Building blocks: messages and threads, channels, reactions

```sh
agent-view thread <id> --limit 20
```
