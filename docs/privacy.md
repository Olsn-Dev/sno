# How your data is handled

Snø has no server and collects nothing. What you put in is saved on your Mac.

## What leaves the computer

| To | What | When |
| --- | --- | --- |
| Claude (Anthropic) | The question, relevant pages of the course material, and for grading your solution and photos | When you use the study tutor |
| Claude | The table of contents of the course book (or the book name and contents you typed), and the topics of today's session | When you ask about pages or chapters, or ask a question during a study session |
| Claude | Each old exam in full, once | When you analyse old exams |
| Claude | Selected pages, topics and quotes from old exams, and your answers | Mock exams, oral training, flashcards and concept map. If there is little material, all pages may be sent |
| Claude | Your wish, the topics, how it is going and the study plan | Only if you press **Ask Claude** when changing the plan |
| Claude | Tasks, deadlines and events | When you type a question to Snø. Events only if you have said yes |
| Claude | Email subjects | Only if you ask about email and have said yes |
| TickTick | New and checked off tasks | Only if you have connected TickTick |
| GitHub | A question whether there is a new version, and the download of it | Once at launch, and when you press Update |

The study tutor runs through your own login in Claude Code and counts against your subscription's limit. Snø handles
no API key.

## What the app only reads

- **Calendar:** the app cannot create, change or delete events. Notes are shown when you open an event and are not passed on.
- **Mail:** the app does not delete, move, mark or send anything. If Mail is closed, it is started hidden in the background.
- **Screenshots:** the text is read with Apple's text recognition on the computer. The image is not saved.

## What the TickTick connection changes

It adds new tasks and checks them off. It changes and deletes nothing else. In shared lists only what is assigned to
you is shown. The key is stored in Keychain.

## What Apple's model does on the computer

Sorting email and making smaller guesses, without using your Claude limit. It can be wrong, and nothing is moved or
deleted.

## How the study tutor is held to the material

Every quoted passage is checked in code against the page before it is shown as a source. Points in the exam analysis
are only taken from the exam's own text, and the sums are done in code. Photos are redrawn at a smaller size first,
so location and other metadata do not come along. Practice tasks are written by AI and may contain errors.

## Backup

The backup is saved where you choose. It holds courses, files, tasks, focus time and appearance, but no keys, email
or connections. The file is **not encrypted**, so keep it where only you can reach it.
