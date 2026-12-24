/**
 * @file
 * @copyright 2026
 * @license MIT
 */

import { type KeyboardEvent, useEffect, useState } from 'react';
import { Box, Button, Dropdown, Input } from 'tgui-core/components';
import { classes } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';

interface AuditDetailRow {
  label: string;
  value: string;
}

export interface AuditLogEntry {
  id: number;
  timestamp: string;
  display_time: string;
  app: string;
  action: string;
  actor: string;
  actor_job: string;
  terminal_name: string;
  location: string;
  database: string;
  target: string;
  field: string | null;
  old_value: string | null;
  new_value: string | null;
  amount: string | null;
  reason: string | null;
  details: string | null;
  title: string;
  sections: AuditDetailRow[][];
}

export interface AuditConsoleData {
  databases: string[];
  actions: string[];
  actions_by_database: Record<string, string[]>;
  page_size: number;
  entries: AuditLogEntry[];
  total_count: number;
  filtered_count: number;
  page: number;
  total_pages: number;
  filter_database: string | null;
  filter_action: string | null;
  search_query: string;
  print_cooldown: number;
  has_data_link: boolean;
  print_server_connected: boolean;
  known_printers: string[];
  selected_printer: string | null;
}

const ACTION_LABELS: Record<string, string> = {
  EDIT: 'Edited',
  CREATE: 'Created',
  DELETE: 'Deleted',
  CITATION_ISSUE: 'Issued',
  CITATION_APPROVE: 'Approved',
  CITATION_CLOSE: 'Closed',
  BUDGET_TRANSFER: 'Transferred',
  PAYROLL_TOGGLE: 'Payroll',
  BONUS_ISSUE: 'Bonus',
};

// Databases of the same department share a color, see AuditConsole.scss
const DATABASE_DEPARTMENTS: Record<string, string> = {
  General: 'general',
  Security: 'security',
  Ticket: 'security',
  Fine: 'security',
  'Arrest Warrant': 'security',
  Medical: 'medical',
  Bank: 'finance',
  Budget: 'finance',
};

const getDatabaseClass = (database: string) =>
  `AuditConsole__database--${DATABASE_DEPARTMENTS[database] ?? 'general'}`;

const getDatabaseLabel = (database: string) =>
  database === 'Arrest Warrant' ? 'Warrant' : database;

const ICON_SIZE = 8;
// 8x8 bitmaps, one string per row, so they look drawn by the terminal itself.
// prettier-ignore
const ACTION_ICONS: Record<string, string[]> = {
  // Pencil
  EDIT: [
    '.....##.',
    '....####',
    '...####.',
    '..####..',
    '.####...',
    '####....',
    '###.....',
    '#.......',
  ],
  // Plus
  CREATE: [
    '...##...',
    '...##...',
    '...##...',
    '########',
    '########',
    '...##...',
    '...##...',
    '...##...',
  ],
  // Bin
  DELETE: [
    '..####..',
    '########',
    '........',
    '.######.',
    '.#.##.#.',
    '.#.##.#.',
    '.#.##.#.',
    '.######.',
  ],
  // Document
  CITATION_ISSUE: [
    '######..',
    '#....##.',
    '#.##.###',
    '#......#',
    '#.####.#',
    '#......#',
    '#.####.#',
    '########',
  ],
  // Tick
  CITATION_APPROVE: [
    '........',
    '.......#',
    '......##',
    '#....##.',
    '##..##..',
    '.####...',
    '..##....',
    '........',
  ],
  // Ticked document
  CITATION_CLOSE: [
    '######..',
    '#....#..',
    '#.##.#..',
    '#.......',
    '#......#',
    '#..#..##',
    '#..####.',
    '##..##..',
  ],
  // Opposing arrows
  BUDGET_TRANSFER: [
    '.....#..',
    '.....##.',
    '########',
    '.....##.',
    '..#..#..',
    '.##.....',
    '########',
    '.##.....',
  ],
  // Coin
  BONUS_ISSUE: [
    '..####..',
    '.#....#.',
    '#..##..#',
    '#.#....#',
    '#.#....#',
    '#..##..#',
    '.#....#.',
    '..####..',
  ],
  // Pause
  PAYROLL_SUSPEND: [
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
  ],
  // Play
  PAYROLL_RESUME: [
    '.##.....',
    '.####...',
    '.######.',
    '.#######',
    '.#######',
    '.######.',
    '.####...',
    '.##.....',
  ],
};

const ALL_ACTIONS = 'All actions';
const ALL_DATABASES = 'All databases';
const LOCAL_PRINTER_OPTION = 'Local Thermal';
// Keep in sync with AUDIT_TRANSFER_SEPARATOR in audit_log.dm
const TRANSFER_SEPARATOR = ' -> ';

const formatAction = (action: string) => ACTION_LABELS[action] ?? action;

// Personnel records are logged as "ID: Name", the ID is only shown on the slip.
const getRecordName = (target: string) =>
  target.match(/^(?!ERR:)[^:]+: (.+)$/)?.[1] ?? target;

interface EntryProps {
  entry: AuditLogEntry;
}

/** Describes an entry as a plain sentence, highlighting who or what it affects. */
const EventSentence = (props: EntryProps) => {
  const { action, amount, database, new_value, target } = props.entry;
  const suffix = amount ? `, ${amount}` : '';

  switch (action) {
    case 'EDIT':
    case 'CREATE':
    case 'DELETE':
      return (
        <>
          {formatAction(action)} <b>{getRecordName(target)}</b>
          {database === 'Record'
            ? "'s record"
            : `'s ${database.toLowerCase()} record`}
        </>
      );
    case 'CITATION_ISSUE':
      if (database === 'Fine') {
        return (
          <>
            Fined <b>{target}</b> {amount}
          </>
        );
      }
      return (
        <>
          Issued {database.toLowerCase()} {database === 'Ticket' ? 'to' : 'for'}{' '}
          <b>{target}</b>
        </>
      );
    case 'CITATION_APPROVE':
    case 'CITATION_CLOSE':
      return (
        <>
          {formatAction(action)} {database.toLowerCase()} for <b>{target}</b>
          {suffix}
        </>
      );
    case 'BUDGET_TRANSFER': {
      const [from, to] = target.split(TRANSFER_SEPARATOR);
      return (
        <>
          Transferred {amount} from <b>{from}</b> to <b>{to}</b>
        </>
      );
    }
    case 'PAYROLL_TOGGLE':
      return (
        <>
          {new_value === 'Suspended' ? 'Suspended' : 'Resumed'} the{' '}
          <b>station payroll</b>
        </>
      );
    case 'BONUS_ISSUE':
      return (
        <>
          Issued bonus to <b>{target}</b>
          {suffix}
        </>
      );
    default:
      return (
        <>
          {formatAction(action)}: <b>{target}</b>
        </>
      );
  }
};

const getIconKey = ({ action, new_value }: AuditLogEntry) => {
  if (action === 'PAYROLL_TOGGLE') {
    return new_value === 'Suspended' ? 'PAYROLL_SUSPEND' : 'PAYROLL_RESUME';
  }
  return action;
};

const ActionIcon = (props: EntryProps) => {
  const bitmap = ACTION_ICONS[getIconKey(props.entry)] ?? [];
  const path = bitmap
    .flatMap((row, y) =>
      [...row].map((pixel, x) => (pixel === '#' ? `M${x} ${y}h1v1h-1z` : '')),
    )
    .join('');

  return (
    <svg
      className="AuditConsole__icon"
      viewBox={`0 0 ${ICON_SIZE} ${ICON_SIZE}`}
      shapeRendering="crispEdges"
      aria-hidden
    >
      <path d={path} fill="currentColor" />
    </svg>
  );
};

/** The labelled line underneath the sentence: what changed, or why. */
const getSubline = (entry: AuditLogEntry) => {
  const { action, details, field, new_value, old_value, reason } = entry;
  if (old_value !== null || new_value !== null) {
    const label = field ?? (action === 'PAYROLL_TOGGLE' ? 'Payroll' : 'Value');
    return `${label}: ${old_value ?? 'None'} \u2192 ${new_value ?? 'None'}`;
  }
  if (reason) {
    return `${action === 'CITATION_CLOSE' ? 'Resolution' : 'Reason'}: ${reason}`;
  }
  return action === 'DELETE' ? details : null;
};

interface LedProps {
  busy?: boolean;
}

const Led = (props: LedProps) => (
  <span
    className={classes([
      'led',
      'AuditConsole__led',
      props.busy && 'AuditConsole__led--busy',
    ])}
  />
);

interface EntryRowProps extends EntryProps {
  selected: boolean;
  onToggle: () => void;
}

const EntryRow = (props: EntryRowProps) => {
  const { entry, onToggle, selected } = props;
  const subline = getSubline(entry);

  const handleKeyDown = (event: KeyboardEvent) => {
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault();
      onToggle();
    }
  };

  return (
    <div
      className={classes([
        'AuditConsole__row',
        'AuditConsole__entry',
        selected && 'AuditConsole__entry--selected',
      ])}
      role="button"
      tabIndex={0}
      aria-pressed={selected}
      onClick={onToggle}
      onKeyDown={handleKeyDown}
    >
      <div className="AuditConsole__dim">{entry.display_time}</div>
      <div>
        <div
          className={classes([
            'AuditConsole__tag',
            getDatabaseClass(entry.database),
          ])}
        >
          {getDatabaseLabel(entry.database)}
        </div>
      </div>
      <div className="AuditConsole__event">
        <ActionIcon entry={entry} />
        <div>
          <div>
            <EventSentence entry={entry} />
          </div>
          {!!subline && <div className="AuditConsole__dim">{subline}</div>}
        </div>
      </div>
      <div>{entry.actor}</div>
    </div>
  );
};

interface PaperSlipProps extends EntryProps {
  onTearOff: () => void;
}

// Longer rows put the value below the label, so that it can use the full width.
const MAX_ROW_LENGTH = 25;

const PaperRow = ({ label, value }: AuditDetailRow) => (
  <div
    className={classes([
      'AuditConsole__paperRow',
      label.length + value.length > MAX_ROW_LENGTH &&
        'AuditConsole__paperRow--stacked',
    ])}
  >
    <div className="AuditConsole__paperLabel">{label}</div>
    <div>{value}</div>
  </div>
);

const PaperSlip = (props: PaperSlipProps) => {
  const { act, data } = useBackend<AuditConsoleData>();
  const { entry, onTearOff } = props;
  const { print_cooldown, selected_printer } = data;

  return (
    <div className="AuditConsole__slip">
      <div className="AuditConsole__slot" />
      <div className="AuditConsole__paper">
        <div className="AuditConsole__paperRow">
          <div>Entry #{entry.id}</div>
          <div>{entry.display_time}</div>
        </div>
        {entry.sections.map((rows, index) => (
          <div className="AuditConsole__paperSection" key={index}>
            {index === 0 && <b>{entry.title}</b>}
            {rows.map((row) => (
              <PaperRow key={row.label} {...row} />
            ))}
          </div>
        ))}
      </div>
      <div className="AuditConsole__slipButtons">
        <Button
          icon="print"
          disabled={print_cooldown > 0}
          tooltip={
            selected_printer
              ? `Print audit record to ${selected_printer}`
              : 'Print thermal audit record'
          }
          onClick={() => act('print_entry', { id: entry.id })}
        >
          Print
        </Button>
        <Button onClick={onTearOff}>Tear off</Button>
      </div>
    </div>
  );
};

const Screen = (props: {
  selectedId?: number;
  onSelect: (entry: AuditLogEntry) => void;
}) => {
  const { act, data } = useBackend<AuditConsoleData>();
  const { onSelect, selectedId } = props;
  const {
    entries = [],
    total_count = 0,
    filtered_count = 0,
    filter_database,
    filter_action,
    search_query = '',
  } = data;

  const [queryInput, setQueryInput] = useState(search_query);

  useEffect(() => {
    setQueryInput(search_query);
  }, [search_query]);

  const submitSearch = (value: string) => {
    if (value !== search_query) {
      act('set_filter', { query: value });
    }
  };

  return (
    <div className="AuditConsole__bezel">
      <div className="AuditConsole__screen">
        <div className="AuditConsole__status">
          <div>
            {filter_database ?? ALL_DATABASES} /{' '}
            {filter_action ? formatAction(filter_action) : ALL_ACTIONS}
          </div>
          <div className="AuditConsole__dim">
            {filtered_count} of {total_count} entries
          </div>
        </div>
        <div className="AuditConsole__row AuditConsole__header">
          <div>Time</div>
          <div>Database</div>
          <div className="AuditConsole__event">Event</div>
          <div>Logged in as</div>
        </div>
        <div className="AuditConsole__entries">
          {entries.length === 0 && (
            <div className="AuditConsole__empty">
              {total_count === 0
                ? 'No database modifications have been recorded yet.'
                : 'No audit entries match the current filters.'}
            </div>
          )}
          {entries.map((entry) => (
            <EntryRow
              key={entry.id}
              entry={entry}
              selected={entry.id === selectedId}
              onToggle={() => onSelect(entry)}
            />
          ))}
        </div>
        <div className="AuditConsole__prompt">
          <div>&gt; Search:</div>
          <Input
            fluid
            monospace
            className="AuditConsole__search"
            placeholder="name, place, or reason, then press Enter"
            value={queryInput}
            onChange={setQueryInput}
            onEnter={submitSearch}
            onBlur={submitSearch}
          />
        </div>
      </div>
      <div className="AuditConsole__frame">
        <div className="AuditConsole__screw" />
        <div className="AuditConsole__brand">Thinktronic</div>
        <div className="AuditConsole__screw" />
      </div>
    </div>
  );
};

/** Doubles as the legend for the colored database tags. */
const DatabaseKeys = () => {
  const { act, data } = useBackend<AuditConsoleData>();
  const { databases = [], filter_database } = data;

  return (
    <div className="AuditConsole__keys">
      {databases.map((database) => {
        const pressed = database === filter_database;
        return (
          <button
            key={database}
            type="button"
            className={classes([
              'AuditConsole__key',
              pressed && 'AuditConsole__key--pressed',
              getDatabaseClass(database),
            ])}
            aria-pressed={pressed}
            onClick={() =>
              act('set_filter', { database: pressed ? null : database })
            }
          >
            <span className="AuditConsole__lamp" />
            {getDatabaseLabel(database)}
          </button>
        );
      })}
    </div>
  );
};

const FilterControls = () => {
  const { act, data } = useBackend<AuditConsoleData>();
  const {
    actions = [],
    actions_by_database = {},
    filter_database,
    filter_action,
    search_query,
  } = data;

  const scopedActions =
    (filter_database && actions_by_database[filter_database]) || actions;
  const actionOptions = [
    { displayText: ALL_ACTIONS, value: ALL_ACTIONS },
    ...scopedActions.map((action) => ({
      displayText: formatAction(action),
      value: action,
    })),
  ];

  return (
    <div className="AuditConsole__controlGroup">
      <Dropdown
        over
        width="110px"
        options={actionOptions}
        selected={filter_action ?? ALL_ACTIONS}
        displayText={filter_action ? formatAction(filter_action) : ALL_ACTIONS}
        onSelected={(value) =>
          act('set_filter', { action: value === ALL_ACTIONS ? null : value })
        }
      />
      <Button
        icon="times"
        tooltip="Clear filters"
        disabled={!filter_database && !filter_action && !search_query}
        onClick={() => act('clear_filters')}
      />
      <Button
        icon="sync"
        tooltip="Refresh entries"
        onClick={() => act('refresh')}
      />
    </div>
  );
};

const PrinterControls = () => {
  const { act, data } = useBackend<AuditConsoleData>();
  const {
    has_data_link,
    known_printers = [],
    print_cooldown,
    print_server_connected,
    selected_printer,
  } = data;
  const busy = print_cooldown > 0;

  return (
    <div className="AuditConsole__controlGroup">
      <Led busy={busy} />
      <Box>{busy ? 'Printing' : 'Printer'}</Box>
      <Dropdown
        over
        width="125px"
        disabled={!print_server_connected || known_printers.length === 0}
        options={[LOCAL_PRINTER_OPTION, ...known_printers]}
        selected={selected_printer ?? LOCAL_PRINTER_OPTION}
        onSelected={(value) =>
          act('select_printer', {
            printer: value === LOCAL_PRINTER_OPTION ? null : value,
          })
        }
      />
      {print_server_connected ? (
        <>
          <Button
            icon="sync"
            tooltip="Refresh network printers"
            onClick={() => act('refresh_printers')}
          />
          <Button
            icon="unlink"
            tooltip="Disconnect from print server"
            onClick={() => act('disconnect_print_server')}
          />
        </>
      ) : (
        <Button
          icon="plug"
          disabled={!has_data_link}
          tooltip={
            has_data_link
              ? 'Connect to mainframe print server'
              : 'No data terminal linked (using local thermal printer)'
          }
          onClick={() => act('connect_print_server')}
        >
          Connect server
        </Button>
      )}
    </div>
  );
};

const PageControls = () => {
  const { act, data } = useBackend<AuditConsoleData>();
  const { page = 1, total_pages = 1 } = data;

  return (
    <div className="AuditConsole__controlGroup">
      <Button
        icon="chevron-left"
        disabled={page <= 1}
        onClick={() => act('set_page', { page: page - 1 })}
      >
        Prev
      </Button>
      <Box>
        Page {page} of {total_pages}
      </Box>
      <Button
        icon="chevron-right"
        iconPosition="right"
        disabled={page >= total_pages}
        onClick={() => act('set_page', { page: page + 1 })}
      >
        Next
      </Button>
    </div>
  );
};

export const AuditConsole = () => {
  // Hold the entry itself, so the slip stays out when newer entries push it off the page.
  const [selected, setSelected] = useState<AuditLogEntry | null>(null);

  return (
    <Window
      title="Database Audit Console"
      width={940}
      height={600}
      buttons={
        <div className="AuditConsole__recording">
          <Led /> Recording
        </div>
      }
    >
      <Window.Content fitted>
        <div className="AuditConsole">
          <div className="AuditConsole__main">
            <Screen
              selectedId={selected?.id}
              onSelect={(entry) =>
                setSelected(entry.id === selected?.id ? null : entry)
              }
            />
            {selected && (
              <PaperSlip entry={selected} onTearOff={() => setSelected(null)} />
            )}
          </div>
          <DatabaseKeys />
          <div className="AuditConsole__controls">
            <FilterControls />
            <PrinterControls />
            <PageControls />
          </div>
        </div>
      </Window.Content>
    </Window>
  );
};
