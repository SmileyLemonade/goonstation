import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import {
  AuditConsole,
  type AuditConsoleData,
  type AuditLogEntry,
} from './AuditConsole';

const mockAct = vi.fn();
let mockData: AuditConsoleData;

vi.mock('../backend', () => ({
  useBackend: () => ({
    data: mockData,
    act: mockAct,
  }),
}));

const baseEntry: AuditLogEntry = {
  id: 1,
  timestamp: '2053-01-01T12:34:56Z',
  display_time: '12:34:56',
  app: 'SecMate',
  action: 'EDIT',
  actor: 'John Doe',
  actor_job: 'Security Officer',
  terminal_name: 'Security computer',
  location: 'Security Wing',
  database: 'Security',
  target: 'a1b2c3: Jane Smith',
  field: 'Criminal Status',
  old_value: 'None',
  new_value: 'Arrest',
  amount: null,
  reason: null,
  details: null,
  title: 'Record edited',
  sections: [
    [{ label: 'Database', value: 'Security' }],
    [{ label: 'Record', value: 'a1b2c3: Jane Smith' }],
    [
      { label: 'Logged in as', value: 'John Doe' },
      { label: '', value: 'Security Officer' },
      { label: 'Location', value: 'Security Wing' },
    ],
  ],
};

const noChange = { field: null, old_value: null, new_value: null };

const getRow = () =>
  document.querySelector<HTMLElement>('.AuditConsole__entry')!;

describe('AuditConsole', () => {
  afterEach(cleanup);

  beforeEach(() => {
    mockAct.mockReset();
    mockData = {
      databases: ['General', 'Security', 'Medical', 'Bank', 'Budget'],
      actions: [
        'EDIT',
        'CREATE',
        'DELETE',
        'BUDGET_TRANSFER',
        'PAYROLL_TOGGLE',
      ],
      actions_by_database: {
        General: ['EDIT', 'CREATE', 'DELETE'],
        Security: ['EDIT', 'CREATE', 'DELETE'],
        Medical: ['EDIT', 'CREATE', 'DELETE'],
        Bank: ['EDIT', 'CREATE', 'DELETE'],
        Budget: ['BUDGET_TRANSFER', 'PAYROLL_TOGGLE'],
      },
      page_size: 25,
      entries: [baseEntry],
      total_count: 1,
      filtered_count: 1,
      page: 1,
      total_pages: 1,
      filter_database: null,
      filter_action: null,
      search_query: '',
      print_cooldown: 0,
      has_data_link: true,
      print_server_connected: false,
      known_printers: [],
      selected_printer: null,
    };
  });

  it('describes an edit as a sentence with the labelled change', () => {
    render(<AuditConsole />);

    const row = getRow();
    expect(row.textContent).toContain("Edited Jane Smith's security record");
    expect(row.textContent).toContain('Criminal Status: None \u2192 Arrest');
    expect(row.textContent).toContain('John Doe');
    expect(row.textContent).not.toContain('a1b2c3');
  });

  it.each<[string, Partial<AuditLogEntry>, string]>([
    [
      'fines',
      {
        action: 'CITATION_ISSUE',
        database: 'Fine',
        target: 'Rex Ford',
        amount: '500\u2abd',
        reason: 'Broke a window',
      },
      'Fined Rex Ford 500\u2abdReason: Broke a window',
    ],
    [
      'tickets',
      { action: 'CITATION_ISSUE', database: 'Ticket', target: 'Rex Ford' },
      'Issued ticket to Rex Ford',
    ],
    [
      'closed warrants',
      {
        action: 'CITATION_CLOSE',
        database: 'Arrest Warrant',
        target: 'Rex Ford',
        reason: 'Time served',
      },
      'Closed arrest warrant for Rex FordResolution: Time served',
    ],
    [
      'transfers',
      {
        action: 'BUDGET_TRANSFER',
        database: 'Budget',
        target: 'Payroll -> Research',
        amount: '2000\u2abd',
      },
      'Transferred 2000\u2abd from Payroll to Research',
    ],
    [
      'payroll changes',
      {
        action: 'PAYROLL_TOGGLE',
        database: 'Budget',
        target: 'Station Payroll',
        old_value: 'Active',
        new_value: 'Suspended',
      },
      'Suspended the station payrollPayroll: Active \u2192 Suspended',
    ],
    [
      'bonuses',
      {
        action: 'BONUS_ISSUE',
        database: 'Bank',
        target: 'Research',
        amount: '100\u2abd each',
      },
      'Issued bonus to Research, 100\u2abd each',
    ],
  ])('describes %s as a sentence', (_name, overrides, expected) => {
    mockData.entries = [{ ...baseEntry, ...noChange, ...overrides }];
    render(<AuditConsole />);

    expect(getRow().textContent).toContain(expected);
  });

  it('only shows the paper slip while an entry is selected', () => {
    render(<AuditConsole />);
    expect(screen.queryByText('Entry #1')).toBeNull();

    fireEvent.click(getRow());
    expect(screen.getByText('Entry #1')).toBeDefined();
    expect(screen.getByText('Record edited')).toBeDefined();
    expect(screen.getByText('Security Officer')).toBeDefined();
    expect(screen.getByText('Security Wing')).toBeDefined();

    fireEvent.click(screen.getByText('Tear off'));
    expect(screen.queryByText('Entry #1')).toBeNull();
  });

  it('tags entries with their database and draws an icon for the action', () => {
    mockData.entries = [
      baseEntry,
      { ...baseEntry, id: 2, database: 'Arrest Warrant' },
    ];
    const { container } = render(<AuditConsole />);

    const tags = container.querySelectorAll('.AuditConsole__tag');
    expect([...tags].map((tag) => tag.textContent)).toEqual([
      'Security',
      'Warrant',
    ]);
    const icon = getRow().querySelector('.AuditConsole__icon path');
    expect(icon?.getAttribute('d')).toBeTruthy();
  });

  it('filters by database when a key is pressed, and clears it again', () => {
    const { rerender } = render(<AuditConsole />);

    fireEvent.click(screen.getByRole('button', { name: 'Medical' }));
    expect(mockAct).toHaveBeenCalledWith('set_filter', { database: 'Medical' });

    mockData = { ...mockData, filter_database: 'Medical' };
    rerender(<AuditConsole />);
    fireEvent.click(
      screen.getByRole('button', { name: 'Medical', pressed: true }),
    );
    expect(mockAct).toHaveBeenLastCalledWith('set_filter', { database: null });
  });

  it('shows empty state when no entries exist', () => {
    mockData.entries = [];
    mockData.total_count = 0;
    mockData.filtered_count = 0;

    render(<AuditConsole />);

    expect(
      screen.getByText('No database modifications have been recorded yet.'),
    ).toBeDefined();
  });

  it('dispatches print_entry when print button is clicked', () => {
    const { container } = render(<AuditConsole />);
    fireEvent.click(getRow());

    const printButton = container
      .querySelector('.fa-print')
      ?.closest('.Button');
    expect(printButton).toBeTruthy();
    fireEvent.click(printButton!);

    expect(mockAct).toHaveBeenCalledWith('print_entry', { id: 1 });
  });

  it('dispatches connect_print_server when print server button is clicked', () => {
    const { container } = render(<AuditConsole />);

    const connectButton = container
      .querySelector('.fa-plug')
      ?.closest('.Button');
    expect(connectButton).toBeTruthy();
    fireEvent.click(connectButton!);

    expect(mockAct).toHaveBeenCalledWith('connect_print_server');
  });
});
