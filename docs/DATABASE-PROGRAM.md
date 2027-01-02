# A window for databases

**State: asked for by Steve, 31 December 2026. Not started.** After the core system and the games, under [Programs to write](../docs/ROADMAP-BACKGROUND.md#programs-to-write). It has no name yet.

## What Steve wants

A graphical program for SQLite. "Make it nice, make it robust, make it do the standard features and have the standard functionality that we would expect."

People should be able to keep a list of records, books or cats in it without knowing SQL, and people who know SQL should find what they are used to.

[DB Browser for SQLite](https://sqlitebrowser.org/) is the well-known one on other systems, and shows what people expect. We write our own from nothing: its code and pictures aren't copied.

## What it does

**The window,** in the standard style, with tabs:

| Tab | What for |
|---|---|
| Tables | Everything in the database: tables, columns, indexes, views, triggers. Make, change, rename and delete them with forms. The SQL is shown before it is done |
| Data | A table as a grid, like a spreadsheet. Add, change and delete rows, sort by a click on a column, filter under each heading, find and replace. Long texts and pictures in a pane beside it |
| SQL | Write and run statements, results in a grid. Several at once, colors, errors at the right line, earlier ones kept, saved as files |

**And**
- New, open, the last ones used, and a double-click on a database in Files
- **Save and Undo:** changes count only after Save. Closing with changes asks first
- In and out: CSV with a preview, SQL text, and results as CSV
- Check the database, make it smaller, and a backup before anything large
- Copy and paste, also to and from other programs. Printing when CalicOS can print
- A small example to play with, and help that explains a database to someone who has never seen one

**Later, if wanted:** forms for one record at a time, simple charts, a drawing of how tables belong together.

## Robust

- **Never lose data.** A copy is kept before the structure changes. A crash or a power cut leaves the old or the new state, as far as our file layer can promise it ([its limits](SQLITE-CALICO-C.md))
- **Large tables:** only the rows on the screen are read. A million rows scroll smoothly
- **A long statement can be stopped,** and the rest of the system goes on meanwhile
- **A database from a stranger is dangerous input.** It runs in ring 3, opens damaged files without harm, and nothing in a database is ever run as a CalicOS document or command
- A database the system uses itself, such as the file index, opens for reading only
- Read-only disks and formats say so, instead of failing at Save

## Before it can start

- [ ] The controls: grid, tabs, text box, lists (16b). **The grid is the largest new part,** and is worth making for every program: Budget and the task manager can use it too
- [ ] SQLite usable from a ring 3 program (11b, 11c)
- [ ] Two programs with the same database open: today each would have its own list of locks. Until that is solved, the second one opens for reading only

## Steps, in order

Each can be used by itself.

1. [ ] Open and look: tables, the grid, sorting, filter
2. [ ] The SQL tab
3. [ ] Change data, Save, Undo
4. [ ] Make and change tables
5. [ ] In and out, check, backup
6. [ ] Example and help

**Tests:** the same actions here and in the original SQLite on Linux must give databases with the same contents, and the original's `integrity_check` says ok. Damaged files, a full disk, power cuts, and a table with a million rows.

## SQLite for programs behind walls

Steve, 2 January 2027, on the questions in the roadmap.

- **May a program behind walls keep a database (SQLite)?** *Suggestion:* yes, only in its own folder, and with a limit on its size. **Answer:** As suggested. "Exactly, yes."
