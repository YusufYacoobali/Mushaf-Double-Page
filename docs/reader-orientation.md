# Reading in portrait and landscape

Rotate with a passage open, an editor active or a sheet visible. Compare the
reference and the unfinished input before and after the rotation. A different
number of visible pages is expected. A change of edition, playback or saved
position needs an explicit action.

## Reading checks

| Starting point | Actions | What to verify |
| --- | --- | --- |
| Welcome and edition picker | Filter by script, compare two editions, pinch either preview, rotate and go back. | Both previews zoom together. The choice of edition and the saved reading position stay intact. |
| Printed page | Select an ayah, collapse the controls and expand them. Try both light and dark controls. | Where the portrait margin permits, the header follows the selection. The header never covers the print. A spread has room for the side controls. |
| Quran navigation | Enter a printed number, open a specific ayah and expand a juz. | Check ۱۲۰۵ in Indo-Pak Classic 11. It opens file 1213. The second quarter of Juz 1 starts at 2:44 in Madani and 2:47 in Indo-Pak. |
| Saved | Create a reading position, sort bookmarks, then move the position. | Sorting only changes the view. Names, colours and page or ayah references survive reopening. |
| Study | Open a translation, choose sources, view a surah summary, expand a tafsir and inspect the share menu. | Arabic remains right-to-left. The menu keeps the selected reference and excludes personal notes. |
| Mushaf & meaning | Tap a printed ayah, hide the meaning, advance and reveal. Test both Back and the book button. | Rotation preserves the reference. Back leaves the reading place unchanged. The book opens the selected page. In Classic 11, 2:282 spans printed pages 92–94. Check all three parts. |
| Read without downloading | Choose An-Nas, pin 114:2 and reopen from Welcome. | The header says An-Nas and 114:2 is focused. Printed editions retain their independent positions. |
| Recitation | Save a repeated range and a queue, change the order, then load a setup while listening. | Loading only edits the controls. Verify Play, Pause, Resume and Stop separately, including with a different ayah selected. |

## Study and daily use

| Starting point | Actions | What to verify |
| --- | --- | --- |
| Memorisation | Recite with the previous ayah as a cue, use a word hint, mark one ayah Again and resume. | The review set contains the missed ayah. Continuing advances by the original passage size. |
| Page turns | Choose a printed page and reveal the next opening. Save a difficult turn, then change editions. | Review uses the original edition. A split ayah can be read in full without duplicating a verse. |
| Similar ayahs | Compare 7:112 with 26:37. Recall what follows 55:13 and 55:16. | Hidden text stays hidden through rotation. The highlighted differences follow the bundled text. |
| Personal and group Khatm | Open a daily portion, check the end marker and return. Divide a group reading and confirm two readers. | Opening a portion never marks it read. Copy remaining excludes confirmed readers. Changing groups asks before replacing progress. |
| Quranic duas and Reflections | Navigate a topic, open a favourite, edit a note, rotate with the keyboard open and return. | The ayah stays visible beside the editor when there is space. Verify save, discard and delete. |
| Journey and Tasbeeh | Browse activity across a month boundary. Rename a custom dhikr, switch counters and reopen. | Calendar dates stay local. Each count stays with its own dhikr. A failed restore protects existing data. |
| Settings and recovery | Switch Day and Night, vary opacity, open an installed copy and test recovery with and without a second edition. | Navigation stays above insets. Cancelling removal or upgrade preserves the installed copy. |

## Classroom and revision checks

1. Open **Follow a lesson** from the 11-line Indo-Pak edition. Use **Go to →
   Page**, choose Madani Classic and enter 48. The choices should cover
   2:282 on printed pages 92, 93 and 94. Open the last part, rotate and
   check that **Go to** retains the teacher’s edition. Cancel an edit, then
   enter 49. It should open at 2:283.
2. Keep three references out of Quran order, remove the middle one, rotate
   and choose **Undo**. Revisit the first, copy the list and use Back. Confirm
   the original reading place and the order of the references. Test
   cancelling **Clear list**. Repeat in the text reader,
   which uses its own Madani layout.
3. Open **Mushaf & meaning** with two translations. Hide the meaning,
   rotate and reveal both. Check a long ayah with independent scrolling
   and verify that a new ayah starts at the top. Swap English and Urdu after
   revealing the meaning. It should remain visible until you move on.
4. Try **Continue from a cue** on Ar-Rahman. Check repeated cues, first-word
   hints and a second round of missed transitions. In **Listen & recall**,
   try media Previous during a prompt. After the prompt, audio should wait
   for a manual choice. Closing the drill must leave other playback alone.
5. In a personal Khatm, mark through 2:60, check that 2:61 is next and undo.
   In a group, pin one assignment, check it off and review the remaining
   assignments. No reading should be credited simply by opening it. Start
   a new group, copy a single assignment and reopen the plan. The group
   size must stay fixed until you confirm **New group reading**.
6. In **What I read**, log 2:1–5 and 2:4–8 on a day with no entries. Look for
   eight distinct ayahs, two rereads and two entries. Edit a date and
   confirm each day’s own totals. Reopen from Settings to test resumption.

## Returning to a passage

| Starting point | Actions | What to verify |
| --- | --- | --- |
| Portrait reader | Tap the page number, paste `٢:٢٥٥` and jump. Clear the selection. Pinch with one finger in the margin. | The reference opens at 2:255. Clearing it keeps the page. A pinch never opens the jump dialog. |
| Study | Pin a verse in the text reader. Scroll to another ayah, change the font and dismiss with Back. Open Tools, then close and reopen the reader. | Tools follows the verse in view. The next session resumes at the pin. |
| Journey | Log a range ending at 2:286. Scroll through the log, edit the entry and return. Leave the month view open past local midnight. | The last ayah is selectable, the history returns to the edited entry and the current date updates. |
| Recitation | Stop a passage, choose another reciter and use Play ayah on the page. During a failed recording retry, start another passage or stop. | Quick play uses the latest choice. A late repair cannot restart playback or replace the new selection. |
| Repair | In a test installation with a broken page, repair the same edition from Settings and go back. Turn one page in either direction. | The current page and adjacent scans load again without restarting. Repairing a copy keeps the selection. |
| Classic | Choose to keep reading offline with a complete 1441H copy also installed, then relaunch. | A healthy Classic copy stays selected. If Classic is unavailable, test recovery using the installed replacement. |

## Verification scope

Flutter widget renders use 390 × 844 and 844 × 390 logical pixels. Additional
tests cover short windows, enlarged text, system insets, foldable layouts and
rejected storage writes. The bundled maps include the ten selectable editions
and the retired Classic edition. The companion traversal test checks every
ayah in all eleven maps. The page-jump test builds an independent list of
every leaf on which each ayah occurs. It checks all 75,470 source-page and
destination-edition combinations, including the opening reference on each
leaf.

The widget fixtures use bundled text and previews, sample reading activity,
test storage and simulated audio. A device release pass still needs full
downloaded pages, live installation and repair, native sharing, audio
interruptions, lock-screen controls, screen readers and physical hinges.
