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

  @I-R4 @waits-code
  Scenario: A program that is not what the plan names does not start
    Given a plan that names the program of "agent" by its digest
    And one byte of that program is changed
    When the plan is checked
    Then the plan is refused and names "agent"

  @I-R4 @waits-code
  Scenario: Extra content next to a program is found
    Given the memory for "agent" holds its program and one other byte that the plan does not name
    When the memory is checked
    Then the start is refused because "agent" would get more than its program

  @I-R5 @waits-monitor
  Scenario: What was in memory before the machine started is gone
    Given a known pattern is written to all free memory before the monitor starts
    When the monitor starts the first bricks
    Then no brick finds the pattern
    And a brick does find it when wiping is switched off

  @I-R6 @waits-hardware
  Scenario: A device does not see what a wipe has not yet written to memory
    Given brick "first" has filled its memory with a known pattern and ends
    When brick "second" gets that memory and its device reads it past the caches
    Then the device does not return the pattern
    And it does return it when the caches are not written back after the wipe
