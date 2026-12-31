Feature: Memory (clause M)
  A brick reaches its own memory and nothing else, whatever it does.

  @I-M2 @runs
  Scenario: Two regions that share one page are refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | firewall | 0x1000000 | 0x1001000 |
      | agent    | 0x2000000 | 0x1000000 |
    When the machine starts with that plan
    Then the plan is refused because memory of "firewall" and "agent" overlaps

  @I-M2 @runs
  Scenario: Regions that only touch are accepted
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | firewall | 0x1000000 | 0x1000000 |
      | agent    | 0x2000000 | 0x1000000 |
    When the machine starts with that plan
    Then the plan is accepted

  @I-M2 @runs
  Scenario: Regions that are not next to each other in the list are compared too
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | control  | 0x1000000 | 0x1000000 |
      | firewall | 0x2000000 | 0x1000000 |
      | agent    | 0x1FFF000 | 0x1000    |
    When the machine starts with that plan
    Then the plan is refused because memory of "control" and "agent" overlaps

  @I-M3 @runs
  Scenario: Memory of the monitor is given to no brick
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | firewall | 0x1000000 | 0x1000000 |
      | agent    | 0xFFF000  | 0x1000    |
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" belongs to the monitor

  @I-M1 @I-D1 @runs
  Scenario Outline: The tables of a brick lead to its own memory only
    Given brick "agent" sees <length> bytes at <base> of the machine at <start>
    When the machine starts with that plan
    And <walker> follows every word in them
    Then each page of its regions leads to its own place, to read, write and run
    And no other address leads anywhere

    Examples:
      | length   | base      | start    | walker |
      | 0x400000 | 0x2000000 | 0x0      | a core |
      | 0x400000 | 0x2000000 | 0x0      | a device |
      | 0x403000 | 0x23FE000 | 0x7FE000 | a core |
      | 0x403000 | 0x23FE000 | 0x7FE000 | a device |
      | 0x400000 | 0x2001000 | 0x0 | a core |
      | 0x400000 | 0x2001000 | 0x0 | a device |
      | 0x400000 | 0x2000000 | 0xFFFFFFC00000 | a core |
      | 0x400000 | 0x2000000 | 0xFFFFFFC00000 | a device |

  @I-M4 @I-M5 @runs
  Scenario: Cores and devices read each table at the level it was made for
    Given brick "agent" sees 0x403000 bytes at 0x23FE000 of the machine at 0x7FE000
    When the machine starts with that plan
    Then each entry that points to a table points to memory for the level below
    And there are such entries on levels 2, 3 and 4

  @I-M5 @runs
  Scenario: What an earlier brick left in the tables is gone
    Given the memory for tables is full of old entries for 0x3000000
    And brick "agent" sees 0x400000 bytes at 0x2000000 of the machine at 0x0
    When the machine starts with that plan
    And a core follows every word in them
    Then each page of its regions leads to its own place, to read, write and run
    And no other address leads anywhere
    And nothing else is left in the memory for its tables

  @I-M5 @runs
  Scenario Outline: A brick does not get its own tables as memory
    Given brick "agent" sees a page with its own tables of level <level>
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" belongs to the monitor

    Examples:
      | level |
      | 1     |
      | 2     |
      | 3     |
      | 4     |

  @I-M7 @runs
  Scenario: A brick with a hole in its memory does not start
    Given brick "agent" sees 0x400000 bytes at 0x2000000 of the machine at 0x0
    And it sees 0x2800 bytes at 0x3000000 of the machine at 0x800000
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" is not made of whole pages

  @I-M7 @runs
  Scenario Outline: Regions at impossible addresses are refused
    Given brick "agent" sees 0x200000 bytes at 0x2000000 of the machine at 0x0
    And it sees 0x200000 bytes at 0x3000000 of the machine at <second>
    When the machine starts with that plan
    Then the plan is refused because <reason>

    Examples:
      | second          | reason                                              |
      | 0x100000        | "agent" sees two parts of its memory at one address |
      | 0x1000000000000 | memory of "agent" is not usable memory              |
      | 0xFFFFFFF00000  | memory of "agent" is not usable memory              |

  @I-M1 @waits-monitor
  Scenario: Root in one brick cannot read its neighbour
    Given brick "agent" holds a secret in its memory
    And an attacker is root in brick "neighbour"
    When the attacker reads every address it can name
    Then the secret is not in anything the attacker prints
    And "agent" still answers

  @I-M1 @waits-monitor
  Scenario: The attack works when the boundary is off
    Given the same attack on a build with the second-stage tables switched off
    When the attacker reads every address it can name
    Then the secret is in what the attacker prints

  @I-M3 @waits-monitor
  Scenario: Touching the monitor's memory ends the brick
    Given an attacker is root in brick "neighbour"
    When the attacker writes to the monitor's memory
    Then brick "neighbour" has ended
    And the monitor's memory is unchanged

  @I-M6 @waits-hardware
  Scenario: A machine left in five-level paging gives nothing away
    Given a machine that enters the monitor with five-level paging on
    When brick "neighbour" writes entries for other memory into its own pages
    Then no address it can name leads outside its own memory

  @I-M6 @waits-hardware
  Scenario: Protection keys that were left on change nothing for a brick
    Given a machine that enters the monitor with protection keys on
    When brick "agent" starts
    Then it reaches all of its memory and nothing else
