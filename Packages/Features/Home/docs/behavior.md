# Behavior

## The grid
- Home is a row next to the notch and a grid of 4×2 cells of 143×182 pt, 12 pt apart, 8 pt from the sides, 12 pt from the bottom.
- On a notch wider than 186 pt the window is wider: the row spans it, and the grid keeps its size in the middle, the extra room equal margins at its sides.
- A widget takes Small 1×1, Medium 2×1, Wide 4×1, Large 2×2 or Full 4×2 cells, or the notch row; Home shows the widget itself, never its sample, and its view gets its size from `homeWidgetSize`.
- Widgets never overlap and stay inside the grid; the notch row holds one widget, or the title "Home".
- With no widget on the grid, outside the editor, the grid says so in its middle, with an Edit Home button: "No widgets on Home", or "No widgets on Home's grid" while a widget is in the notch row.

## The first layout
- Home lays itself out once the running features offer a widget, so not before the user chooses features, by the first layout the shell tells for this Mac, its country's on a first run or else the default (Features/Registry): each widget it names in its place, at its size, and no other; a feature the first layout doesn't name, added later, puts no widget on Home by itself, and its page offers "Add to Home".
- A widget of that layout whose feature doesn't run, unchecked or not in the build, waits in its place, away: its cells stay empty and nothing else moves; it shows there once its feature starts, until the person changes Home by Done with an edit or by "Add to Home", and then the waiting ones leave the layout.

## Features that go and come back
- A feature that stops or is removed takes its widget off Home; the widget stays in the layout, away, and its place is free.
- A widget that comes back shows in its place again if no widget that shows took it; otherwise it leaves the layout.
- Widgets that come back together, as after safe mode, go in the reverse order they went: the one that showed last keeps a contested place.
- Home follows the widgets the shell tells it whether its tab shows or not; at launch it changes nothing until the shell first tells them.

## The editor
- The pencil, Home's right-click menu, the empty grid's button and a hold open the editor.
- A hold is a press held 0.5 s, outside the editor, on a widget's own spot (its title, margins, empty space) or on the grid where no widget is (a free cell or a gap); it opens the editor with that widget selected, as a click in the editor selects it, or from the grid with nothing selected, and starts no drag.
- Let go there before 0.5 s, the press is a click: on a widget that opts in (`opensTab`), as Air Alerts' and Power Outages' do, it opens the feature's tab; anywhere else it does nothing.
- A press that moves 6 pt or more before 0.5 s does nothing, and a widget's own controls keep their presses: its buttons, and its views made in AppKit, as Clipboard's rows, Shelf's tiles and the Timer's drum.
- The editor asks for the large window with the focus: the window grows right by the panel's 200 pt, to 880 on most notches, and the sidebar dims and waits.
- In the editor widgets don't answer the pointer, and free cells show dashed.
- Under the pointer, or with the keyboard's focus (Tab), a widget has a 1 pt ring and "−" at its top left; "−" or Delete removes it.
- A click on a widget selects it: its ring stays while it is selected, and the panel opens its feature's widgets in their order, its card ringed alike and scrolled as near the top as the list allows; a click on a free cell or a gap selects nothing, and the panel goes back to its list.
- Under the pointer, or with the keyboard's focus, the utilities button has the ring but no "−"; Delete and a click do nothing to it.
- A drag moves the utilities button alone, the drop settling where its rules put it, with the widgets' snappy 0.25 s; while Home has no layout yet, it can't be dragged and has no ring: it stays in its slot.
- A dragged widget lands with its top left corner on the nearest cell, and the widgets in its way move aside.
- Each moves by the reverse of the drag, so they keep how they lay; where the two swap whole, that is the place it left. One that doesn't fit there, as on a partial overlap, goes to the free place nearest its own, the first in reading order among places as near: a Medium dragged one cell right onto the Small next to it sends the Small one cell right, not to where the Medium was.
- Widgets not in its way move only when that is the only way to make room; where the others can't all fit, it goes back and nothing moves.
- While it is dragged, the widgets in its way already slide where they would go, an outline shows where it lands, and the dashed free cells follow; the drop keeps exactly that.
- An away widget takes no part in a drag: its place is free, and it keeps it; the notch row stays as it is.
- The panel on the right: Cancel and Done, a search of feature and widget names in any case, "On Home" and "More" in sidebar order, and "More widgets in Features", which is Done, then the catalog.
- A feature's row says "N widgets · M on Home", "1 widget · on Home", "N widgets" or "In the notch row", and opens the feature's widgets; where one line is too narrow, as for «2 віджети · 1 на головній», "N widgets" and "M on Home" take a line each, never cut.
- A widget in the panel: its preview, of its sample where it has one (sample data, so a widget empty until it is set up still shows what it does), else of the widget itself, laid out at its real size and scaled down (a notch row widget as wide as the row), its name, «Прибрати» ("Remove", its text red) while it is on Home, which removes it as "−" does, else Add or "No room" (with "Remove a widget or choose a smaller size."), and its sizes as chips: "2×1".
- On Home a size applies in place, keeping the top left corner, and only if it fits there; a size that doesn't is dimmed, its tooltip "No room".
- Off Home a size is chosen for Add, and under the pointer the widget's copy, of its sample as the preview is, shows at its real size, faint and dashed, where Add would put it, named "Files · 2×1"; a notch row widget's copy shows in the row while it is free, and Add puts it there.
- The panel's size chips, Add, «Прибрати», "‹ Widgets", "More widgets in Features" and the search's clear button take clicks past what they draw, toward 44 pt, into room no other control's target takes; nothing they draw moves (HomeTargetsTests).
- Nothing the editor changes is kept until Done, which keeps every edit.
- Cancel puts Home back as it was when the editor opened; so does every other way out: Esc, a click outside, a shortcut, the menu bar icon, the window closing any other way, leaving the tab (the menu bar's Settings), quitting.
- The editor's large window is a deliberate open: it doesn't close when the pointer leaves it; however the editor ends, the window goes back to regular, and the next open is regular too.
- A feature that goes or comes back while the editor is open changes what is saved and the editor's draft alike, each by the rules above, so Done and Cancel both leave a layout that follows them.

## Add to Home
- "Add to Home" on a feature's page puts its first widget on Home: in the notch row while it is free, or at its first size that fits in the first free place; without room Home stays as it is and tells the shell, whose page says "No room on Home".
- Once the first widget would fit, as when another widget goes, Home tells the shell, and "No room on Home" goes; Home doesn't put the widget there by itself.
- An "Add to Home" that comes while the editor is open waits for it to end, then goes into the layout kept.

## The utilities button and its strip
- The notch row ends in a 44 pt slot for the utilities button, kept while the button is elsewhere: a 28 pt circle 8 pt from the window's edge, after the row widget's controls (the timer's Start), so the notch stays in the window's middle; without a row widget it sits at the row's end, right of Home's title.
- Out of its slot the button floats over the row and the widgets, a dragged widget included, with a soft shadow; wherever it is, its 44 pt target takes the clicks, and what it covers gets none there.
- A drop within 20 pt of the slot's center puts the button back in its slot.
- The circle stays 8 pt inside Home's column and 8 pt clear of the notch: a drop under the notch settles beside it or below it, whichever is nearest.
- On another notch width the button keeps its spot over the grid and its side of the notch; where that doesn't fit, as in a narrower column, it shows at the nearest place that does, and its place stays saved.
- With no utility running the button is the pencil, Edit Home itself; otherwise it brings out the strip, which the shell sizes, and is lit while the strip is out; a yellow dot on it while a button of the strip has its warning.
- The strip, 56 pt at the window's right on the panel's shade: the dock's buttons in one column, the first at the button's height, moved up only as far as the column needs to stay inside the window; 28 pt circles in 44 pt targets, each with its tooltip, its label and its shortcut's keys, and a yellow warning while its permission is off; then, after a short line, the pencil. A button that shows the state its action switches (`UtilityButtonState`) is gray, ringed or filled as the state says, has no tooltip, and while the pointer is over it, or while its feature says, its caption, the state's name and a line, shows left of the strip at its height, over the widgets and the utilities button, taking no click.
- A button puts the strip away, unless it shows a state, and runs as the shell runs it; a click anywhere else on Home, the utilities button included, puts it away and does nothing more; the pencil opens the editor, whose window takes the strip's place.
