Feature: Envelope (clause E)
  A brick gets what the plan gives it, once, when it starts.

  @I-E1 @runs
  Scenario: A region past the end of memory is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base       | length    |
      | agent | 0x3F000000 | 0x1000001 |
    When the memory of the plan is checked
    Then the plan is refused because "agent" does not fit

  @I-E1 @runs
  Scenario: A length that makes the end address wrap around is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base   | length             |
      | agent | 0x1000 | 0xFFFFFFFFFFFFF000 |
    When the memory of the plan is checked
    Then the plan is refused because "agent" does not fit

  @I-E1 @runs
  Scenario: An empty region is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base   | length |
      | agent | 0x1000 | 0x0    |
    When the memory of the plan is checked
    Then the plan is refused because "agent" does not fit

  @I-E2 @waits-monitor
  Scenario: A running brick does not get more memory
    Given brick "agent" runs with 2 GB
    When a new plan names "agent" unchanged and starts brick "second"
    Then "agent" reaches the same addresses as before and no others

  @I-E3 @waits-code
  Scenario: Memory of a running brick is not handed out
    Given brick "agent" runs
    When a new plan keeps "agent" and gives part of its memory to brick "second"
    Then the plan is refused because "agent" holds that memory
    And "agent" still runs

  @I-E4 @waits-code
  Scenario Outline: Only regions made of whole pages are accepted
    Given a machine with memory up to 0x40000000
    And a plan that gives "agent" a region of <length> at <base>
    When the memory of the plan is checked
    Then the plan is <answer>

    Examples:
      | base   | length | answer                                            |
      | 0x1000 | 0x1000 | accepted                                          |
      | 0x1800 | 0x1000 | refused because "agent" is not made of whole pages |
      | 0x1000 | 0x1800 | refused because "agent" is not made of whole pages |

  @I-E5 @waits-code
  Scenario Outline: A region over registers of the machine is refused
    Given a machine with <registers> at <base>
    When a plan gives a region at <base> to brick "agent"
    Then the plan is refused and names the <registers>

    Examples:
      | registers                | base         |
      | IOMMU                    | 0xFEB80000   |
      | interrupt controller     | 0xFEE00000   |
      | PCI configuration space  | 0xE0000000   |
      | interrupt message range  | 0xFDF8000000 |

  @I-E5 @waits-code
  Scenario: A region over memory that the firmware calls usable is accepted
    Given a machine whose firmware calls 0x100000000 to 0x200000000 usable memory
    When a plan gives a region at 0x100000000 to brick "agent"
    Then the plan is accepted
