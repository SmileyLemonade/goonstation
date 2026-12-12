/**
 * @file
 * @copyright 2026
 * @license MIT
 */

import { useEffect, useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  Section,
  Stack,
  Table,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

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
  details: string | null;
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

const DATABASE_COLORS: Record<string, string> = {
  General: 'light-grey',
  Security: 'red',
  'Arrest Warrant': 'red',
  Ticket: 'orange',
  Fine: 'orange',
  Medical: 'teal',
  Bank: 'green',
  Budget: 'green',
};

const ACTION_LABELS: Record<string, { label: string; color: string }> = {
  EDIT: { label: 'Edit', color: 'yellow' },
  CREATE: { label: 'Create', color: 'green' },
  DELETE: { label: 'Delete', color: 'red' },
  CITATION_ISSUE: { label: 'Issued', color: 'yellow' },
  CITATION_APPROVE: { label: 'Approved', color: 'green' },
  CITATION_CLOSE: { label: 'Closed', color: 'yellow' },
  BUDGET_TRANSFER: { label: 'Transfer', color: 'yellow' },
  PAYROLL_TOGGLE: { label: 'Payroll', color: 'yellow' },
  BONUS_ISSUE: { label: 'Bonus', color: 'green' },
};

const ALL_OPTION = 'All';
const LOCAL_PRINTER_OPTION = 'Local Thermal';

const formatAction = (action: string) => {
  return ACTION_LABELS[action] ?? { label: action, color: 'label' };
};

const getDatabaseColor = (database: string) => {
  return DATABASE_COLORS[database] ?? 'light-grey';
};

const renderChangeCell = (entry: AuditLogEntry) => {
  const hasDiff = entry.old_value !== null || entry.new_value !== null;

  return (
    <Box>
      {entry.field && (
        <Box bold color="label">
          {entry.field}
        </Box>
      )}
      {hasDiff && (
        <Box>
          <Box as="span" color="bad">
            {entry.old_value ?? 'None'}
          </Box>
          {' -> '}
          <Box as="span" color="good">
            {entry.new_value ?? 'None'}
          </Box>
        </Box>
      )}
      {entry.details && <Box color="light-grey">{entry.details}</Box>}
    </Box>
  );
};

export const AuditConsole = () => {
  const { act, data } = useBackend<AuditConsoleData>();
  const {
    databases = [],
    actions = [],
    actions_by_database = {},
    entries = [],
    total_count = 0,
    filtered_count = 0,
    page = 1,
    total_pages = 1,
    filter_database = null,
    filter_action = null,
    search_query = '',
    print_cooldown = 0,
    has_data_link = false,
    print_server_connected = false,
    known_printers = [],
    selected_printer = null,
  } = data;

  const [queryInput, setQueryInput] = useState(search_query);

  useEffect(() => {
    setQueryInput(search_query);
  }, [search_query]);

  const databaseOptions = [ALL_OPTION, ...databases];
  const scopedActions =
    (filter_database && actions_by_database[filter_database]) || actions;
  const actionOptions = [
    { displayText: ALL_OPTION, value: ALL_OPTION },
    ...scopedActions.map((action) => ({
      displayText: formatAction(action).label,
      value: action,
    })),
  ];

  const hasFilters = Boolean(filter_database || filter_action || search_query);
  const printerOptions = [LOCAL_PRINTER_OPTION, ...known_printers];

  const submitSearch = (value: string) => {
    act('set_filter', { query: value });
  };

  return (
    <Window title="Database Audit Console" width={940} height={600}>
      <Window.Content>
        <Stack vertical fill>
          <Stack.Item>
            <Section
              title="Filters"
              buttons={
                <Stack>
                  {hasFilters && (
                    <Stack.Item>
                      <Button
                        icon="times"
                        color="transparent"
                        onClick={() => act('clear_filters')}
                      >
                        Clear
                      </Button>
                    </Stack.Item>
                  )}
                  <Stack.Item>
                    <Button icon="sync" onClick={() => act('refresh')}>
                      Refresh
                    </Button>
                  </Stack.Item>
                </Stack>
              }
            >
              <Stack align="center">
                <Stack.Item>
                  <Box color="label" mr={0.5}>
                    Database:
                  </Box>
                </Stack.Item>
                <Stack.Item>
                  <Dropdown
                    width="140px"
                    options={databaseOptions}
                    selected={filter_database ?? ALL_OPTION}
                    onSelected={(value) =>
                      act('set_filter', {
                        database: value === ALL_OPTION ? null : value,
                      })
                    }
                  />
                </Stack.Item>
                <Stack.Item>
                  <Box color="label" ml={1} mr={0.5}>
                    Action:
                  </Box>
                </Stack.Item>
                <Stack.Item>
                  <Dropdown
                    width="130px"
                    options={actionOptions}
                    selected={filter_action ?? ALL_OPTION}
                    displayText={
                      filter_action
                        ? formatAction(filter_action).label
                        : ALL_OPTION
                    }
                    onSelected={(value) =>
                      act('set_filter', {
                        action: value === ALL_OPTION ? null : value,
                      })
                    }
                  />
                </Stack.Item>
                <Stack.Item grow ml={1}>
                  <Input
                    fluid
                    placeholder="Search actor, target, location, field, or details..."
                    value={queryInput}
                    onChange={(value) => setQueryInput(value)}
                    onEnter={(value) => submitSearch(value)}
                    onBlur={(value) => {
                      if (value !== search_query) {
                        submitSearch(value);
                      }
                    }}
                  />
                </Stack.Item>
                <Stack.Item>
                  <Button
                    icon="search"
                    onClick={() => submitSearch(queryInput)}
                  >
                    Search
                  </Button>
                </Stack.Item>
              </Stack>
            </Section>
          </Stack.Item>

          <Stack.Item grow>
            <Section
              fill
              scrollable
              title={`Audit Entries (${filtered_count} / ${total_count})`}
              buttons={
                <Stack align="center">
                  <Stack.Item>
                    <Box color="label" mr={0.5}>
                      Printer:
                    </Box>
                  </Stack.Item>
                  <Stack.Item>
                    <Dropdown
                      width="140px"
                      disabled={
                        !print_server_connected || known_printers.length === 0
                      }
                      options={printerOptions}
                      selected={selected_printer ?? LOCAL_PRINTER_OPTION}
                      onSelected={(value) =>
                        act('select_printer', {
                          printer:
                            value === LOCAL_PRINTER_OPTION ? null : value,
                        })
                      }
                    />
                  </Stack.Item>
                  {print_server_connected ? (
                    <>
                      <Stack.Item>
                        <Button
                          icon="sync"
                          tooltip="Refresh network printers"
                          onClick={() => act('refresh_printers')}
                        />
                      </Stack.Item>
                      <Stack.Item>
                        <Button
                          icon="unlink"
                          tooltip="Disconnect from print server"
                          onClick={() => act('disconnect_print_server')}
                        />
                      </Stack.Item>
                    </>
                  ) : (
                    <Stack.Item>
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
                        Print Server
                      </Button>
                    </Stack.Item>
                  )}
                </Stack>
              }
            >
              {entries.length === 0 ? (
                <NoticeBox info>
                  {total_count === 0
                    ? 'No database modifications have been recorded yet.'
                    : 'No audit entries match the current filters.'}
                </NoticeBox>
              ) : (
                <Table>
                  <Table.Row header>
                    <Table.Cell collapsing>#</Table.Cell>
                    <Table.Cell collapsing>Time</Table.Cell>
                    <Table.Cell collapsing>Database</Table.Cell>
                    <Table.Cell collapsing>Action</Table.Cell>
                    <Table.Cell>Credentials</Table.Cell>
                    <Table.Cell>Location</Table.Cell>
                    <Table.Cell>Target</Table.Cell>
                    <Table.Cell>Change / Details</Table.Cell>
                    <Table.Cell collapsing />
                  </Table.Row>
                  {entries.map((entry) => {
                    const actionMeta = formatAction(entry.action);
                    return (
                      <Table.Row key={entry.id} className="candystripe">
                        <Table.Cell collapsing color="label">
                          {entry.id}
                        </Table.Cell>
                        <Table.Cell collapsing fontFamily="monospace">
                          {entry.display_time}
                        </Table.Cell>
                        <Table.Cell collapsing>
                          <Box bold color={getDatabaseColor(entry.database)}>
                            {entry.database}
                          </Box>
                          <Box fontSize={0.85} color="label">
                            {entry.app}
                          </Box>
                        </Table.Cell>
                        <Table.Cell collapsing>
                          <Box bold color={actionMeta.color}>
                            {actionMeta.label}
                          </Box>
                        </Table.Cell>
                        <Table.Cell>
                          <Box bold>{entry.actor}</Box>
                          <Box fontSize={0.85} color="label">
                            {entry.actor_job}
                          </Box>
                        </Table.Cell>
                        <Table.Cell>
                          <Box>{entry.location}</Box>
                          <Box fontSize={0.85} color="label">
                            {entry.terminal_name}
                          </Box>
                        </Table.Cell>
                        <Table.Cell>{entry.target}</Table.Cell>
                        <Table.Cell>{renderChangeCell(entry)}</Table.Cell>
                        <Table.Cell collapsing textAlign="right">
                          <Button
                            icon="print"
                            tooltip={
                              selected_printer
                                ? `Print audit record to ${selected_printer}`
                                : 'Print thermal audit record'
                            }
                            disabled={print_cooldown > 0}
                            onClick={() => act('print_entry', { id: entry.id })}
                          />
                        </Table.Cell>
                      </Table.Row>
                    );
                  })}
                </Table>
              )}
            </Section>
          </Stack.Item>

          <Stack.Item>
            <Section>
              <Stack align="center" justify="space-between">
                <Stack.Item color="label">
                  Page {page} of {total_pages}
                </Stack.Item>
                <Stack.Item>
                  <Stack>
                    <Stack.Item>
                      <Button
                        icon="chevron-left"
                        disabled={page <= 1}
                        onClick={() => act('set_page', { page: page - 1 })}
                      >
                        Prev
                      </Button>
                    </Stack.Item>
                    <Stack.Item>
                      <Button
                        icon="chevron-right"
                        iconPosition="right"
                        disabled={page >= total_pages}
                        onClick={() => act('set_page', { page: page + 1 })}
                      >
                        Next
                      </Button>
                    </Stack.Item>
                  </Stack>
                </Stack.Item>
              </Stack>
            </Section>
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
