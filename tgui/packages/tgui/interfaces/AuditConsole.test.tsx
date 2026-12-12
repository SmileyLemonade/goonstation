import { fireEvent, render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

import { AuditConsole, type AuditConsoleData } from './AuditConsole';

const mockAct = vi.fn();
let mockData: AuditConsoleData;

vi.mock('../backend', () => ({
  useBackend: () => ({
    data: mockData,
    act: mockAct,
  }),
}));

describe('AuditConsole', () => {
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
      entries: [
        {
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
          target: 'Jane Smith (a1b2c3)',
          field: 'Criminal Status',
          old_value: 'None',
          new_value: 'Arrest',
          details: null,
        },
      ],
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

  it('renders audit entries with credentials, location, and diff', () => {
    render(<AuditConsole />);

    expect(screen.getByText('John Doe')).toBeDefined();
    expect(screen.getByText('Security Wing')).toBeDefined();
    expect(screen.getByText('Jane Smith (a1b2c3)')).toBeDefined();
    expect(screen.getByText('Criminal Status')).toBeDefined();
    expect(screen.getByText('None')).toBeDefined();
    expect(screen.getByText('Arrest')).toBeDefined();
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
