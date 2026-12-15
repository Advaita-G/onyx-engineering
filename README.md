# Onyx

Onyx is a native Mac assistant. Its school organizer, **Atlas**, puts assignments from different classes on one timeline so you can see which days are busiest and what’s due next.

Import a Schoology calendar, see the next seven days, and click a date to filter the list. The agenda runs locally in SwiftUI. No login, API key, or model download.

![Atlas showing a fictional week, course counts, two assignments due today and two tomorrow](docs/atlas.png)

## Try Atlas

On a Mac with macOS 14 or later and recent Xcode Command Line Tools, run

```sh
git clone https://github.com/Advaita-G/onyx-engineering.git
cd onyx-engineering
make run
```

1. Start with the sample week. Pick the busiest day, then select a course. Click the day again to clear it.
2. Press **⌘F** to find an assignment. Check it off and open **Done** to bring it back.
3. Press **⌘O** to import a local Schoology calendar export. You can try [Sample.ics](Examples/Sample.ics) first.

### What happens to your data

The export is a snapshot. Import a new file to see changes. Atlas keeps event titles, courses and dates in memory. When you reopen the app, it starts with the sample week. Reimport the calendar to restore your checkoffs. Only hashes of completed event IDs are saved in `~/Library/Application Support/Onyx/Atlas/checkoffs.json`. The sample never writes progress.

**Done means you checked the item off on this Mac.** Atlas cannot confirm a submission or change anything in Schoology. Keep actual exports out of Git.

## How it works

- [Calendar reader](Atlas/AtlasCalendar.swift) reads individual events, unfolds wrapped lines, handles local, UTC and named time zones, and keeps all-day deadlines open through the end of the day. It uses a due date when present and otherwise shows the event start. Course labels come from categories, then location, then a Schoology fallback.
- [Agenda](Atlas/AtlasAgenda.swift) keeps dates, courses, search and completion filters together. Matching UIDs retain checkoffs when a deadline changes. A bad import leaves the current list in place.
- [Native view](Atlas/AtlasView.swift) uses one filtered set for the week chart and list. The sidebar shows totals across the whole snapshot. Undated items appear last.
- [Run journal](RunJournal.swift) is a separate component from the assistant. If an agent stops between recording its intent and writing the result, recovery reports an unknown outcome once. The caller must check what actually happened before retrying.

The calendar reader accepts UTF-8 exports up to 5 MB and 5,000 events. Repeating events and unsupported time zones produce an error. It ignores attachments, alarms, descriptions and external links. It does not implement continuous sync.

The journal keeps up to 50 records and filters out entries older than 24 hours. It uses AES-GCM and refuses to replace a lost or damaged key when a journal exists. Its key lives beside the encrypted file, so someone with access to both could read it. Use one process per journal.

## Verify locally

```sh
make test     # calendar, progress and journal regression tests
make build    # build and verify a locally signed app in .build
make preview  # render five synthetic views offscreen in .build
```

[Calendar tests](Tests/AtlasTests.swift) · [Recovery tests](RunJournalTests.swift) · [My other projects](https://advaitagupta.com)

This public edition includes a working Atlas app and the recovery journal. The full voice assistant, personal integrations and school accounts stay private.

Built by Advaita Gupta with help from Codex and Claude.
