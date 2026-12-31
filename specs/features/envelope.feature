Feature: Envelope (clause E)
  A brick gets what the plan gives it, once, when it starts.

  @I-E1 @runs
  Scenario: A region past the end of memory is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base       | length    |
      | agent | 0x3F000000 | 0x1001000 |
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" is not usable memory

  @I-E1 @runs
  Scenario: A length that makes the end address wrap around is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base      | length             |
      | agent | 0x1000000 | 0xFFFFFFFFFFFFF000 |
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" is not usable memory

  @I-E1 @runs
  Scenario: An empty region is refused
    Given a machine with memory up to 0x40000000
    And a plan with these regions
      | owner | base      | length |
      | agent | 0x1000000 | 0x0    |
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" is not usable memory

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

  @I-E4 @runs
  Scenario Outline: Only regions made of whole pages are accepted
    Given a machine with memory up to 0x40000000
    And a plan that gives "agent" a region of <length> at <base>
    When the machine starts with that plan
    Then the plan is <answer>

    Examples:
      | base      | length | answer                                                       |
      | 0x1001000 | 0x1000 | accepted                                                     |
      | 0x1001800 | 0x1000 | refused because memory of "agent" is not made of whole pages |
      | 0x1001000 | 0x1800 | refused because memory of "agent" is not made of whole pages |

  @I-E5 @runs
  Scenario Outline: A region outside usable memory is refused, for example where registers are
    Given a machine whose firmware calls 0x0 to 0x80000000 usable memory
    And its firmware also calls 0x100000000 to 0x200000000 usable memory
    And a plan that gives "agent" a region of 0x1000 at <base>, where the <registers> is
    When the machine starts with that plan
    Then the plan is refused because memory of "agent" is not usable memory

    Examples:
      | registers                | base         |
      | IOMMU                    | 0xFEB80000   |
      | interrupt controller     | 0xFEE00000   |
      | PCI configuration space  | 0xE0000000   |
      | interrupt message range  | 0xFDF8000000 |

  @I-E5 @runs
  Scenario: A region over memory that the firmware calls usable is accepted
    Given a machine whose firmware calls 0x100000000 to 0x200000000 usable memory
    And a plan that gives "agent" a region of 0x1000 at 0x100000000
    When the machine starts with that plan
    Then the plan is accepted
