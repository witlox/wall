Feature: No residue (clause R)
  A new brick finds its program and nothing that an earlier brick left.

  @I-R1 @waits-monitor
  Scenario: Memory of a brick that ended is empty for the next one
    Given brick "first" has filled all its memory with a known pattern
    When "first" ends and a plan gives the same memory to brick "second"
    Then "second" does not find the pattern in its memory
    And it does find it when wiping is switched off

  @I-R2 @waits-hardware
  Scenario: Registers and cached entries do not survive a brick
    Given brick "first" has filled every register it can reach with a known pattern
    When "first" ends and brick "second" starts on the same cores
    Then "second" does not find the pattern in any register at its first instruction
    And no address that only "first" could reach works for "second"
    And it does find the pattern when the clearing is switched off

  @I-R3 @waits-monitor
  Scenario: A program that waits for its start is out of reach
    Given the control brick has left a plan and a program and has ended
    When every running brick reads and writes every address it can name
    Then the program is unchanged when it starts
    And what the plan did not use is empty

  @I-R4 @runs
  Scenario Outline: A program that is not what the plan names does not start
    Given a signed plan that would be accepted
    And one byte of the <which> program of <brick> is changed
    When the machine starts with that plan
    Then the plan is refused because the program of <brick> is not what the plan names

    Examples:
      | which  | brick      |
      | first  | "firewall" |
      | second | "firewall" |
      | first  | "control"  |
      | second | "control"  |
      | second | "store"    |

  @I-R4 @runs
  Scenario: A long program is checked to its last byte
    Given a signed plan that would be accepted
    And the program of "agent" is longer than what the monitor looks at in one go
    And one byte of the first program of "agent" is changed
    When the machine starts with that plan
    Then the plan is refused because the program of "agent" is not what the plan names

  @I-R4 @runs
  Scenario: A long program starts
    Given a signed plan that would be accepted
    And the program of "agent" is longer than what the monitor looks at in one go
    When the machine starts with that plan
    Then "agent" finds its program and nothing else

  @I-R4 @runs
  Scenario: Extra content next to a program is gone
    Given a signed plan that would be accepted
    And other bytes right after the program of "agent" and at the end of its memory
    When the machine starts with that plan
    Then "agent" finds its program and nothing else

  @I-R5 @runs
  Scenario: What was in memory before the machine started is gone
    Given a signed plan that would be accepted
    And a machine whose firmware calls 0x0 to 0x18000000 usable memory
    And its firmware also calls 0x19000000 to 0x40000000 usable memory
    And a known pattern is in all memory that is not the monitor's
    When the machine starts with that plan
    Then no brick finds the pattern, and it is nowhere in the memory for bricks

  @I-R5 @runs
  Scenario: A brick does find old content when wiping is switched off
    Given a signed plan that would be accepted
    And a known pattern is in all memory that is not the monitor's
    And wiping is switched off
    When the machine starts with that plan
    Then "agent" finds the pattern

  @I-R6 @waits-hardware
  Scenario: A device does not see what a wipe has not yet written to memory
    Given brick "first" has filled its memory with a known pattern and ends
    When brick "second" gets that memory and its device reads it past the caches
    Then the device does not return the pattern
    And it does return it when the caches are not written back after the wipe
