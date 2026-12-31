Feature: Cores (clause K)
  A brick has its cores to itself.

  @I-K1 @waits-code
  Scenario: Two hyperthreads of one core do not go to two bricks
    Given a machine on which threads 0 and 8 are the same core
    When a plan gives thread 0 to "agent" and thread 8 to "firewall"
    Then the plan is refused and names that core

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

  @I-K3 @waits-code
  Scenario: Cores are not promised twice
    Given a machine with 8 cores
    When a plan gives 6 cores to "agent" and 4 cores to "firewall"
    Then the plan is refused because 10 cores do not fit in 8
