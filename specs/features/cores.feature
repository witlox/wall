Feature: Cores (clause K)
  A brick has its cores to itself.

  @I-K1 @runs
  Scenario: Two bricks do not share a core
    Given a machine with 8 cores, and each number stands for a core with all its hyperthreads
    And a plan that gives core 0 to "agent" and core 0 to "firewall"
    When the machine starts with that plan
    Then the plan is refused because "agent" and "firewall" share a core

  @I-K1 @waits-hardware
  Scenario: A core comes with all its hyperthreads
    Given a real machine on which threads 0 and 8 are the same core
    When a plan gives that core to "agent"
    Then thread 0 and thread 8 both run "agent" or nothing

  @I-K1 @runs
  Scenario: Bricks that are not next to each other in the plan are compared too
    Given a machine with 8 cores, and each number stands for a core with all its hyperthreads
    And a plan that gives core 0 to "agent" and core 1 to "firewall"
    And it also gives core 0 to "third"
    When the machine starts with that plan
    Then the plan is refused because "agent" and "third" share a core

  @I-S9 @I-F1 @waits-code
  Scenario: A brick that ends does not stop its neighbour
    Given bricks "agent" and "firewall" run on one core each
    When "agent" touches an address that is not its own
    Then "agent" has ended and the core of "firewall" still runs "firewall"

  @I-K2 @waits-hardware
  Scenario Outline: A brick cannot disturb a neighbour's core
    Given brick "agent" counts up once per second on its own core
    And an attacker is root in brick "neighbour"
    When the attacker sends <signal> to that core
    Then "agent" goes on counting and has seen no interrupt

    Examples:
      | signal            |
      | an interrupt      |
      | an NMI            |
      | a reset           |
      | a start-up signal |

  @I-K3 @runs
  Scenario: Cores that do not exist are not promised
    Given a machine with 8 cores, and each number stands for a core with all its hyperthreads
    And a plan that gives 4 cores to "agent" and the 2 after them to "firewall"
    And it also gives the 4 after them to "third"
    When the machine starts with that plan
    Then the plan is refused because the cores of "third" do not exist
