# How your data is handled

Snø has no server and collects nothing. What you put in is saved on your Mac.

## What leaves the computer

Where the table says Claude, it goes to the AI you have picked under Settings: Claude (Anthropic) or Gemini through
Antigravity (Google). Picking another one clears the chat with Snø and asks again before events, tasks or email
subjects are sent. A conversation already started in the study tutor is sent along with your next question in it.
The chat of each course is saved on your Mac, in Snø's own folder, until you start a new one or remove the course. Pictures you attach are saved with it and removed with it.

| To | What | When |
| --- | --- | --- |
| Claude (Anthropic) | The question, as much of the earlier chat as you choose under the memory in the chat (the last 2, 8 or 24 answers), relevant pages of the course material, and for grading your solution and photos | When you use the study tutor |
| Claude | Pictures and PDF pages you attach in the chat, the latest ones also with your follow-up questions | Only when you press Send, in the chat or in the notch |
| Claude | Instructions for how to describe a figure, which Snø then draws on your Mac. Follow-up questions only carry the title of an earlier figure | When you ask for a figure, or always if Snø may draw when it explains |
| Claude | More pages of the material | When the first ones were not enough, at most two more rounds |
| Claude, and its web search | The question and the course's name. A follow-up is rewritten so that it can be understood without the chat, or sent with your two questions before it. No text from the material | When the material does not have the answer and web search is on in Settings |
| Claude | What you write in guided mode, earlier turns of that round (the last 8, 16 or 40, by the same choice) and pages about the topic | While guided mode is on |
| Claude | The topic, pages about it and your answers | When you take a level's test |
| Claude | The table of contents of the course book (or the book name and contents you typed), and the topics of today's session | When you ask about pages or chapters, or ask a question during a study session |
| Claude | Each old exam in full, once | When you analyse old exams |
| Claude | Selected pages, topics and quotes from old exams, and your answers | Mock exams, oral training, flashcards and concept map. If there is little material, all pages may be sent |
| Claude | Your wish, the topics, how it is going and the study plan | Only if you press **Ask Claude** when changing the plan |
| Claude | Tasks, deadlines and events | When you type a question to Snø. Events only if you have said yes |
| Claude | What you write, course names, levels per day and left, exam dates and free weekdays | Only when you use **Tell Snø** on the dashboard |
| Claude | The part of the screen you marked and what you write about it | Only when you send a question from the notch |
| Claude | Email subjects | Only if you ask about email and have said yes |
| The server of your calendar link | A request for the calendar | Only if you have connected a course calendar: once an hour while Snø is open, and when you press Sync now |
| TickTick | New and checked off tasks | Only if you have connected TickTick |
| GitHub | A question whether there is a new version, and the download of it | Once at launch, and when you press Update |

The study tutor runs through your own login in Claude Code or the Antigravity CLI and counts against that account's
limit. Snø handles no API key. If your Antigravity login is a Google Cloud project billed by use, the use is billed
there.

Antigravity saves every conversation, so Snø has it save into a temporary folder that is removed after the answer. If
Snø or your Mac is shut down while an answer is being written, that folder stays among your Mac's temporary files until
macOS clears them. What Google keeps is governed by your Antigravity account's terms.

## Web search

It is the only tool the AI is ever given, and only for one separate request that holds the question and the course's
name. A follow-up such as "yes please" is first rewritten as a question of its own. If that one copies text from your
material, your own last two questions are sent along instead. It can be turned off under Settings. Claude is started with its search tool alone. Antigravity is started with
its search tool, and every other call is denied and stops the program. What the search finds may be wrong, and the
answer is marked as coming from the web.

## What the app only reads

- **Calendar:** the app cannot create, change or delete events. Notes are shown when you open an event and are not passed on.
- **Course calendar:** read from the private link you paste. Whoever has the link can see your calendar, so it is stored
  in Keychain and sent only to its own server. The events are saved on your Mac until you disconnect. Descriptions are
  only shown to you, and the events are sent to your AI only if you have said yes.
- **Mail:** the app does not delete, move, mark or send anything. If Mail is closed, it is started hidden in the background.
- **Scanned pages:** PDF pages without text of their own are read with Apple's text recognition on the computer. The text
  is saved with the rest of the file, and is sent to your AI in the same way as other course material.
- **Screenshots you import courses or tasks from:** the text is read with Apple's text recognition on the computer. The
  image is not saved.

## Snø in the notch

Off until you turn it on under Settings. Marking part of the screen needs macOS's permission for screen recording; Snø
takes a picture only when you choose to mark something. Spotify and Music tell the whole Mac what they are playing, and
Snø shows it without saving it. The buttons for pause and next track ask macOS for permission to control the player,
and so does reading the song's cover, whose colors the bars take. Snø asks Spotify for the address of the cover and
fetches the picture from Spotify's picture server. The bars sway by themselves. Only if you turn on **Follow the music**
under Settings does Snø listen to the sound of Spotify or Music while the bars are on the screen. That needs macOS's permission for system audio recording. The sound
is only measured on your Mac, never saved or sent.

## What the TickTick connection changes

It adds new tasks and checks them off. It changes and deletes nothing else. In shared lists only what is assigned to
you is shown. The key is stored in Keychain.

## What Apple's model does on the computer

Sorting email and making smaller guesses, without using your AI limit. It can be wrong, and nothing is moved or
deleted.

## How the study tutor is held to the material

Every quoted passage is checked in code against the page before it is shown as a source. Points in the exam analysis
are only taken from the exam's own text, and the sums are done in code. Photos are redrawn at a smaller size first,
so location and other metadata do not come along. Practice tasks are written by AI and may contain errors.

## Backup

The backup is saved where you choose. It holds courses, files, chats with their pictures, tasks, focus time and appearance, but no keys, email
or connections. The file is **not encrypted**, so keep it where only you can reach it.
