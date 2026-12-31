Feature: Fail closed (clause F)
  What cannot be checked does not start, and what misbehaves ends.

  @I-F1 @waits-monitor
  Scenario: An instruction that the hardware hands to the monitor ends the brick
    Given brick "neighbour" runs next to "agent"
    When "neighbour" runs an instruction that the monitor has to handle and does not need to
    Then "neighbour" has ended and the reason is logged
    And "agent" still answers

  @I-F2 @waits-monitor
  Scenario: A filter that fails to load its rules lets nothing through
    Given brick "firewall" stands between "agent" and the network card
    And its rules file has a mistake in it
    When all bricks have started
    Then no packet from "agent" reaches the network
    And packets do reach it when the mistake is corrected

  @I-F3 @runs
  Scenario Outline: Without a boundary nothing starts
    Given a signed plan that would be accepted
    And a machine on which <boundary> is switched off
    When the machine starts with that plan
    Then no brick runs because <boundary> is missing or off

    Examples:
      | boundary             |
      | nested paging        |
      | the IOMMU            |
      | interrupt remapping  |

  @I-F3 @waits-monitor
  Scenario Outline: The monitor sees by itself that a boundary is off
    Given a machine on which <boundary> is switched off in the firmware
    When the monitor starts
    Then no brick runs and the reason is logged

    Examples:
      | boundary             |
      | nested paging        |
      | the IOMMU            |
      | interrupt remapping  |

  @I-F4 @waits-monitor
  Scenario: Calling the monitor gets a brick nothing
    Given an attacker is root in brick "neighbour"
    When the attacker runs every instruction that calls a monitor
    Then each one ends "neighbour" or fails inside it as an illegal instruction
    And the monitor has done nothing for it, and no other brick has noticed

  @I-F5 @waits-monitor
  Scenario: Two bricks that end at once are handled one after the other
    Given bricks "first" and "second" run
    When both end at the same moment
    Then the log shows one stop completed before the other began
    And all their memory is empty

  @I-F6 @waits-code
  Scenario: The engine does not start a plan that asks for the monitor
    Given a signed plan that says partition mode
    When it is given to the engine on an ordinary Linux
    Then no brick has started and the message names the mode

  @I-F7 @waits-code
  Scenario: Two cores of one brick report its end
    Given the control brick runs on two cores and leaves no plan
    When both cores report at the same time that it ended
    Then the control brick was started again once, and it still runs
