# HxTradeHelper

[![GitHub stars](https://img.shields.io/github/stars/hamed-nasrollahi/HxTradeHelper?style=social)](https://github.com/hamed-nasrollahi/HxTradeHelper/stargazers)
[![GitHub forks](https://img.shields.io/github/forks/hamed-nasrollahi/HxTradeHelper?style=social)](https://github.com/hamed-nasrollahi/HxTradeHelper/network/members)
[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](LICENSE)

A MetaTrader 5 chart panel for intraday traders: reference levels and
session tools for live trading, a manual back-testing workflow with
win/lose statistics, and a one-click trade journal that exports your day's
trades with clean chart screenshots and stores them in MariaDB.

The panel is an MQL5 indicator (`hx_trade_helper.mq5`) with three tabs:

| Tab | Purpose |
|-----|---------|
| **TR** (Trade) | Chart preparation and live-trading tools |
| **TE** (Test) | Manual back-testing markers and statistics |
| **JR** (Journal) | End-of-day journal export |

The panel is a narrow, two-column layout (tool buttons are at most two per
row); the TR/TE/JR tab selectors are colored separately from the rest so
they stand out as navigation rather than tools.

## Expert Advisor edition

**HxTradeHelperEA** shares the indicator's TR, TE and JR controls. The dark
**TM** tab can submit real orders. The TE buttons still place manual test
markers. Attach only one edition per chart. Choose a separate chart if
another EA is running.

Switching periods on the same chart keeps the active tab, drawings, enabled
lines, moving averages, trade markers and BT Lines settings. The EA keeps
this state in memory during period changes. Removing it or restarting MT5
starts a new panel session.

The indicator passes its line settings and drawing cache to the next
timeframe through a temporary chart-specific file in
`MQL5\Files\HxTradeHelper`. The indicator reads and removes that file
on reload. This preserves the view during a timeframe change only.

BT Lines uses the same 1–2,000 day setting. Both editions cache daily and weekly
bars, draw historical daily lines near the visible dates and update them
in batches as you scroll. Only nearby dates appear in the object list.
L1, L2, L3 and their zone settings apply to historical days. Give the
chart a moment to finish drawing after large jumps. The strategy list
and news load in the background. Explicit Load and export operations
still wait for their responses.

### Trade management

Use **Position** in TM to cycle through the four chart corners, or drag
the Hx Helper title bar for a custom location. The EA saves offsets from
the nearest chart edges under `MQL5\Files\HxTradeHelper` for each symbol
and magic number. Switching tabs and resizing the chart retain that anchor.

The ticket row cycles through filled positions matching the chart symbol
and EA magic number. Check the ticket, side and size before choosing
**Close 50%** or **Free trade**. Confirm the selected action in TM within
15 seconds. Neither action opens a new position or requires an entry
checklist. If the position changes before confirmation, review it again.

- **Close 50%** rounds the close amount down to a valid lot step and shows
  the amount before confirmation. It refuses to close if either part would
  be smaller than the broker minimum.
- **Free trade** moves the SL to entry immediately if the price and broker
  constraints allow it. It keeps TP and leaves a better stop alone. Fees
  and slippage can still cause a net loss.

Select **TM** to expand the same panel. Set Buy or Sell, then cycle
Market, Pending or Stop Limit. Pending chooses limit or stop from entry
relative to the market. Stop Limit has a separate trigger and limit price.
Set the SL and TP by typing, dragging the lines, or using the keys below.
Moving the SL above entry selects Sell and below entry selects Buy. The
target follows the new direction. This works with the S key, a dragged
stop or a typed SL price. A quote crossing the stop does not switch sides.
The read-only fields show lots and estimated loss at the stop in account
currency. The Lots number turns red when free margin is insufficient and
returns to teal when the warning clears. If MT5 cannot check the full
request yet, the preview estimates margin for the proposed order alone.
Volume rounds down to the broker's step. The estimate excludes
fees and gaps. Actual losses can exceed the estimate.

For market orders, set **Slip (pts)** in TM. The initial value comes from
`MaxDeviationPoints` (10 by default). Zero requires an exact quote match.
The panel saves this setting per account and magic number. With a point
size of 0.01, 10 points allow a price movement of 0.10 in either direction.
Sizing reserves room for the adverse end of this range, so a larger
tolerance may reduce lots. The EA keeps the reviewed size and checks the
latest quote against the original review price, then passes any unused
deviation to the broker. Risk checks still apply. The limit controls
submission and cannot guarantee the final fill price.

| Key | Action |
|---|---|
| Backtick | Minimize or restore |
| Tab / O | Switch side / cycle order type |
| E / S / P | Place entry / SL / TP at the pointer |
| Shift+S / Shift+P | Switch SL / TP between price and points |
| H | Show or hide planning lines |
| Shift+T | Review an order in TM |
| Enter | Confirm an active Shift+T review |

Type an item and press **+ Add**. Use **–** twice to remove it. Every item
must be checked, and an empty checklist blocks orders. Changing the setup
clears checks. After **Shift+T**, release Shift and press **Enter** within
30 seconds to send. A mouse-only review uses **Confirm and send**. The EA repeats the checks before submission. The checklist and
risk limits are saved in `MQL5\Files\HxTradeHelper\TM_<account>_<magic>.txt`.
Approvals are never saved. Set `TradeMagicNumber` in EA inputs (default 53).

- Defaults are 1% of balance per trade, 3% daily loss, three open positions
  and 3% combined open risk. Panel values override initial defaults.
- Daily loss uses all symbols and magic numbers, netting closed trades
  since broker midnight including deal-linked costs. Its reference balance
  is current balance less that net P&L. Floating P&L is excluded.
- Open risk is each filled position's potential loss from entry to its
  current stop, floored at zero, plus the proposed order. A missing stop
  blocks submission. Pending orders don't reserve capacity. They can fill
  later even if the limits have since been reached. The checks apply only
  to submissions by this EA and do not close positions.
- **Move SL to entry** defaults off. Enable before submission and enter a
  whole TPx multiple. At 2R, for example, the exit-side quote must move
  twice the initial stop distance in your favor. Place TP beyond that
  trigger. The EA keeps TP and never loosens a better stop. Management
  requires the EA running on the symbol, matching magic, the original
  break-even order comment and opening stop data, and trading permission.
  Moving to entry does not cover fees or slippage.

### Build the EA from source

1. Keep this repository in `MQL5\Indicators\Hx\HxTradeHelper` and install
   the uploader DLL as described below.
2. From the repository root, run
   `dotnet publish dotnet/HxHelperAsync -c Release -r win-x64`.
   Copy `dotnet\HxHelperAsync\bin\Release\net8.0\win-x64\publish\HxHelperAsync.dll`
   to `MQL5\Libraries`.
3. Copy `EA\HxTradeHelperEA.mq5` to `MQL5\Experts\Hx` and compile that copy
   in MetaEditor. Refresh Expert Advisors in Navigator and attach
   **HxTradeHelperEA** with DLL imports allowed. Algo Trading can stay off
   for chart analysis. Sending orders and managing stops require permission.

## Screenshots

![Trade tab with reference levels and fib tools](assets/screenshots/trade-tab.svg)

![Test tab with manual back-testing controls](assets/screenshots/test-tab.svg)

![Journal tab export controls](assets/screenshots/journal-tab.svg)

### Dashboard

![Dashboard overview: KPI tiles, equity curve and monthly P/L](assets/screenshots/overview.png)

![Dashboard breakdown: net P/L by strategy with a grouped stats table](assets/screenshots/breakdown.png)

![Dashboard trades list with strategy tagging and mistake review](assets/screenshots/trades.png)

## Features

### Trade tab

- **Reference lines** — yesterday's open/high/low/close, the day before
  yesterday's close, last week's close, and a "week map" (last week's
  high/low with 25/50/75% levels)
- **Round-number levels** — three configurable step grids (L1/L2/L3,
  defaults tuned for XAU/USD) drawn across today's range
- **ATR bands** — yesterday's close ± daily ATR
- **Sessions** — Tokyo/London/New York vertical session lines plus
  countdown labels (open/close timers), and a candle-close countdown and
  spread display (input toggles)
- **News countdown** — optionally fetches the weekly calendar from the
  dashboard's `/api/news` (through the uploader DLL; the dashboard itself
  caches and refreshes from ForexFactory at most once an hour), keeps only
  today's orange/red-impact events for your currencies, and lists a
  countdown to each — switching to a LIVE remaining-time display while an
  event is in progress; shows "No news for today" once today's events
  have all passed (or if there were none)
- **Order blocks** — one-click rectangles for daily / H4 / H1 /
  support-resistance zones
- **Moving averages** — EMA 20/60/200 toggles
- **Fib tools** — three fib variants (dark gray, orange, gray) with
  SL/E/TP1..TP7 levels

### Test tab (manual back-testing)

- **Sell / Buy planners** — drag-adjustable trade elements showing SL/TP
  zones, pip distances and R:R live while you move them
- **W-B / L-B / W-S / L-S** — mark a win/lose buy/sell at the chart
  center; markers are fib objects you can reposition
- **Stats** — on-chart W/L count, win % and R-sum overlay
- **Export** — writes all markers to `backTest_<date>.csv` (+ JSON
  sidecar), sorted chronologically
- **Rst / CLC** — reset markers and counters, or recount from the chart

### Jrnl tab (trade journal)

One click on **Export Journal**:

1. Collects **today's trades from the account history** (closed positions
   plus still-open positions opened today) — all symbols, not just the
   current chart
2. Writes `trades_<date>.csv` and `trades_<date>.json` with symbol, type,
   win/lose result, planned R:R, entry/SL/TP/close prices, profit and
   open/close times
3. Captures **H1, M5 and M1 screenshots per trade**, scrolled to the
   trade's entry bar, on freshly opened charts with a clean black & white
   scheme — objects drawn on your working charts never appear in them
4. **POSTs the JSON to the dashboard's import endpoint**, which upserts
   into MariaDB (re-exporting is safe; open trades update once they close)

One click on **Export All** backfills the journal:

1. Collects the **entire account trade history** (every closed position
   plus currently open ones) — no screenshots, so it stays fast even for
   large histories
2. Writes `trades_all_<date>.json` to the `TradesHistory` folder
3. POSTs the JSON to the dashboard flagged `skip_existing`, so **position
   ids already in the database are left untouched** — existing rows (and
   their strategy assignments) are never overwritten; only new trades are
   inserted. The API response reports `saved` and `skipped` counts in the
   Experts log.

One click on **Today to API** re-syncs just today so far, without writing
CSVs or screenshots:

1. Collects **today's trades from the account history** (closed positions
   plus still-open positions opened today) — all symbols, not just the
   current chart
2. Writes `trades_today_<date>.json` to the `TradesHistory` folder
3. POSTs the JSON to the dashboard **without** `skip_existing`, so today's
   trades are updated on the dashboard as they progress or close (unlike
   **Export All**, which only backfills trades the database doesn't have yet)

Output layout under `MQL5\Files`:

```
TradesHistory\
└── 2026.07.02\
    ├── trades_2026.07.02.csv
    ├── trades_2026.07.02.json
    └── XAUUSD\
        └── 09_30_987654321\
            ├── PERIOD_H1.png
            ├── PERIOD_M5.png
            └── PERIOD_M1.png
```

## Repository layout

| Path | Contents |
|------|----------|
| `hx_trade_helper.mq5` | The indicator (panel, tools, journal export) |
| `DialogHx.mqh`, `TradeElement.mqh` | Dialog subclass and the drag-adjustable trade planner element |
| `dotnet/HxTradeUploader/` | .NET 8 Native AOT library the indicator calls to POST the journal to the dashboard |
| `dotnet/schema.sql` | MariaDB setup: database, `trades` table, application user |
| `dotnet/README.md` | DLL build/install details |
| `dashboard/` | Next.js analytics dashboard: journal import endpoint, strategy tagging, statistics, equity curve, Docker deployment |
| `dashboard/README.md` | Dashboard setup details |

## Installation

### 1. Indicator

Keep the repository in `MQL5\Indicators\Hx\HxTradeHelper`. The indicator
uses `DialogHx.mqh`, `TradeElement.mqh`, `IndicatorRuntime.mqh`, plus
`EA\Renderer.mqh` and `EA\Async.mqh`. Keep those relative paths intact.
Install both libraries below and compile `hx_trade_helper.mq5` in MetaEditor.

### 2. Uploader and background request DLLs

Requires the .NET 8 SDK and the Visual Studio 2022 C++ workload (Native
AOT uses the MSVC linker):

```
cd dotnet/HxTradeUploader
dotnet publish -c Release -r win-x64
cd ../HxHelperAsync
dotnet publish -c Release -r win-x64
```

Copy `HxTradeUploader.dll` and `HxHelperAsync.dll` from each project's
`bin\Release\net8.0\win-x64\publish` directory into
`MQL5\Libraries`, then enable *Tools → Options → Expert Advisors → Allow
DLL imports* (and the same option on the indicator's Common tab when
attaching it). Both DLLs are self-contained and require no .NET runtime on the
trading machine.

### 3. Database and dashboard (optional, for the MariaDB journal)

```
cd dashboard
DB_PASSWORD=<pick-a-password> docker compose up -d --build
```

This starts MariaDB (schema applied automatically) and the analytics
dashboard on <http://localhost:3000>, whose `POST /api/import` endpoint
receives the indicator's journal uploads — set the indicator's `ApiUrl`
input to `http://<dashboard-host>:3000/api/import`. See
`dashboard/README.md` for using an existing MariaDB instead. Without the
dashboard running, the journal still writes the CSV/JSON files and
screenshots locally; only the upload step is skipped (with a note in the
Experts log).

## Key inputs

| Input | Default | Meaning |
|-------|---------|---------|
| `JournalBasePath` | `TradesHistory` | Base folder for all exports/screenshots (under `MQL5\Files`) |
| `ApiUrl` | `http://127.0.0.1:3000/api/import` | Dashboard import endpoint |
| `ApiKey` | *(empty)* | Sent as `X-Api-Key` header when set |
| `UploadToApi` | `true` | POST the journal to the dashboard after export |
| `showCandleTime` / `showSessions` / `showSlipage` | `false` | Candle-close countdown, session timers, spread label (1-second timer starts only if one is enabled) |
| `ShowNews` | `false` | Fetch the calendar and show the red/orange event countdown |
| `NewsCurrencies` | *(empty)* | CSV currency filter for events; empty = the chart symbol's base and profit currencies |
| `NewsWindowMinutes` | 2 | Countdown appears when the next event is within this window |
| `NewsDurationMinutes` | 15 | How long an event stays "LIVE" after its release time |
| `NewsAlertMinutes` | 15 | `Alert()` heads-up this many minutes before a major (High impact) event |
| `NewsCloseMinutes` | 11 | `Alert()` reminder to close open trades this many minutes before a major event (only fires while a position is open) |
| `NewsFeedUrl` | `https://trade.hamex.ee/api/news` | Dashboard news endpoint (`?currencies=` is appended automatically) |
| `Level1/2/3` | 1.25 / 2.50 / 5.00 | Round-number grid steps (price units) |
| `ATR_Period` | 14 | Daily ATR period for the bands |
| `SummerTime` | `false` | DST adjustment for session times |
| `tradeRisk` | 1.0 | R multiple a win counts for in the back-test stats |

Colors, line styles and widths for every drawn element are exposed as
inputs as well.

## Notes

- The indicator is multi-instance safe: attach it to several charts of
  different symbols at once; all drawn objects and the panel are
  per-chart. The journal export is account-wide regardless of which chart
  triggers it.
- The journal reads **real account trade history** (deals), so results,
  prices and times match your broker statement; R:R is computed from the
  SL/TP recorded on the deals.
- MQL5 indicators may not call `WebRequest`, which is why the upload goes
  through the native DLL instead.

## License

[CC BY-NC-SA 4.0](LICENSE) — free for personal, non-commercial use. If you
modify and redistribute the code, you must credit Hamed Nasrollahi and
keep derivatives under the same license. Commercial use requires
permission from the author.

## Stargazers over time

[![Star History Chart](https://api.star-history.com/svg?repos=hamed-nasrollahi/HxTradeHelper&type=Date)](https://star-history.com/#hamed-nasrollahi/HxTradeHelper&Date)

If this project helps your trading workflow, consider giving it a ⭐.
