Feature: Memory (clause M)
  A brick reaches its own memory and nothing else, whatever it does.

  @I-M2 @runs
  Scenario: Two regions that share one byte are refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | firewall | 0x1000000 | 0x1000001 |
      | agent    | 0x2000000 | 0x1000000 |
    When the memory of the plan is checked
    Then the plan is refused because "firewall" and "agent" overlap

  @I-M2 @runs
  Scenario: Regions that only touch are accepted
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | firewall | 0x1000000 | 0x1000000 |
      | agent    | 0x2000000 | 0x1000000 |
    When the memory of the plan is checked
    Then the plan is accepted

  @I-M2 @runs
  Scenario: Regions that are not next to each other in the list are compared too
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner    | base      | length    |
      | monitor  | 0x0       | 0x1000000 |
      | firewall | 0x1000000 | 0x1000000 |
      | agent    | 0xFFF000  | 0x1000    |
    When the memory of the plan is checked
    Then the plan is refused because "monitor" and "agent" overlap

  @I-M1 @waits-code
  Scenario: The tables of a brick lead to its own memory only
    Given brick "agent" has 4 MB at 0x2000000, which it sees at 0x0
    When its tables are built and then walked for each page up to 1 GB
    Then each page below 4 MB leads to the same place in its memory
    And every other page leads nowhere

  @I-M1 @waits-code
  Scenario: A page that is partly outside the region is not mapped
    Given brick "agent" has a region that ends in the middle of a page
    When the entry for its last page is made
    Then the entry is empty

  @I-M4 @waits-code
  Scenario: An entry cannot point to a table of another brick
    Given bricks "agent" and "firewall" each have memory for their tables
    When an entry for "agent" is made that points to a table of "firewall"
    Then the entry is empty

  @I-M4 @I-M5 @waits-code
  Scenario: An entry cannot point to a table of the wrong level
    Given brick "agent" has separate memory for its tables of each level
    When an entry in a table of level 3 is made that points to one of its own tables of level 1
    Then the entry is empty

  @I-M5 @waits-code
  Scenario: What an earlier brick left in the tables is gone
    Given the memory for the tables of "agent" is full of entries of an earlier brick
    When the tables of "agent" are built and then walked
    Then no address leads to memory of the earlier brick

  @I-M7 @waits-code
  Scenario: A brick with a hole in its memory does not start
    Given brick "agent" has a region that cannot be mapped completely
    When its tables are built
    Then the start is refused and names that region

  @I-M7 @waits-code
  Scenario Outline: Regions at impossible addresses are refused
    Given brick "agent" has a region that it sees at 0x0
    And a second one that it sees at <second>, each 2 MB long
    When its tables are built
    Then the start is refused because <reason>

    Examples:
      | second          | reason                        |
      | 0x100000        | the two regions meet          |
      | 0x1000000000000 | the second one is out of range |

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
