# Onyx

Onyx is a native Mac assistant. This repo contains its [action journal](RunJournal.swift) and [Atlas](#try-atlas), a standalone SwiftUI calendar app. The voice assistant and personal integrations stay private.

## Did the action happen before the app quit?

Imagine asking Onyx to create a file. The app quits before it can tell you it succeeded. Trying again could create a duplicate. Assuming it worked could leave you with nothing.

Onyx writes down the intended action before it starts. If that record is still open on restart, recovery marks the outcome **unknown** and reports it once. The caller must check the actual result before retrying.

### Reproduce both interruptions

On a Mac with macOS 14 or later and recent Xcode Command Line Tools, run

```sh
git clone https://github.com/Advaita-G/onyx-engineering.git
cd onyx-engineering
make test
```

The [test](RunJournalTests.swift) starts a child process in a temporary directory and makes it exit before it can record completion. Only the interruption point changes.

| When the process exits | File on disk | First recovery | Second recovery |
| --- | --- | --- | --- |
| Just before writing | Absent | Unknown | No new report |
| Just after writing | Present | Unknown | No new report |

**What happens when the log fills up?** The old version kept the last 50 entries. A slow action could vanish while newer ones finished. Now the journal drops the oldest closed entry first. If all 50 are open, the next start fails before the caller acts. The test holds one action open while 60 others finish and checks that recovery still finds it.

The journal filters entries older than 24 hours and uses AES-GCM. The key sits beside the encrypted file, so someone with access to both could read it. A missing or damaged key produces an error. Use one process per journal. Recovery cannot guarantee exactly-once execution.

## Try Atlas

Atlas imports a Schoology calendar into a local week view. Run `make run` from the same folder to try it with a fictional week. No login or API key is required.

![Atlas showing a fictional week, course counts, two assignments due today and two tomorrow](docs/atlas.png)

1. Start with the sample week. Pick the busiest day, then select a course. Click the day again to clear it.
2. Press **⌘F** to find an assignment. Check it off and open **Done** to bring it back.
3. Press **⌘O** to import a local Schoology calendar export. You can try [Sample.ics](Examples/Sample.ics) first.

### What happens to your data

The export is a snapshot. Import a new file to see changes. Atlas keeps event titles, courses and dates in memory. When you reopen the app, it starts with the sample week. Reimport the calendar to restore your checkoffs. Only hashes of completed event IDs are saved in `~/Library/Application Support/Onyx/Atlas/checkoffs.json`. The sample never writes progress.

**Done means you checked the item off on this Mac.** Atlas cannot confirm a submission or change anything in Schoology. Keep actual exports out of Git.

### How Atlas works

- [Calendar reader](Atlas/AtlasCalendar.swift) reads individual events, unfolds wrapped lines, handles local, UTC and named time zones, and keeps all-day deadlines open through the end of the day. It uses a due date when present and otherwise shows the event start. Course labels come from categories, then location, then a Schoology fallback.
- [Agenda](Atlas/AtlasAgenda.swift) keeps dates, courses, search and completion filters together. Matching UIDs retain checkoffs when a deadline changes. A bad import leaves the current list in place.
- [Native view](Atlas/AtlasView.swift) uses one filtered set for the week chart and list. The sidebar shows totals across the whole snapshot. Undated items appear last.

The calendar reader accepts UTF-8 exports up to 5 MB and 5,000 events. Repeating events and unsupported time zones produce an error. It ignores attachments, alarms, descriptions and external links. It does not implement continuous sync.

## Build and verify

```sh
make build    # build and verify a locally signed app in .build
make preview  # render five synthetic views offscreen in .build
```

[Calendar tests](Tests/AtlasTests.swift) · [Recovery tests](RunJournalTests.swift) · [My other projects](https://advaitagupta.com)

Built by Advaita Gupta with help from Codex and Claude.
