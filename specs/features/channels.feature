Feature: Channels (clause C)
  Two bricks reach each other only through a channel that names both.

  @I-C1 @I-C6 @waits-code
  Scenario: A channel that only one of two bricks names is refused
    Given a plan with bricks "firewall" and "agent"
    And only "firewall" names a channel to "agent"
    When the plan is checked
    Then the plan is refused and names that channel

  @I-C1 @I-C6 @waits-code
  Scenario: A channel that both bricks name is accepted
    Given a plan with bricks "firewall" and "agent"
    And each of them names a channel to the other
    When the plan is checked
    Then the plan is accepted

  @I-C1 @waits-monitor
  Scenario: A third brick does not reach a channel
    Given a channel between "firewall" and "agent" that holds a secret
    And an attacker is root in brick "neighbour"
    When the attacker reads every address it can name
    Then the secret is not in anything the attacker prints
    And "agent" does read the secret

  @I-C2 @waits-monitor
  Scenario: A channel survives the end of one brick
    Given a channel between "firewall" and "agent", in which "firewall" has written a message
    When "agent" ends
    Then "firewall" still runs and still reads its message

  @I-C4 @waits-monitor
  Scenario: A replacement with the same name joins the channel
    Given a channel between "firewall" and "agent", and "agent" has ended
    When a new plan starts a new "agent"
    Then the new "agent" and "firewall" exchange a message
    And "firewall" was not restarted

  @I-C4 @waits-code
  Scenario: A brick with another name does not join
    Given a channel between "firewall" and "agent", and "agent" has ended
    When a plan lets brick "stranger" join that channel
    Then the plan is refused because the missing end is called "agent"

  @I-C5 @waits-monitor
  Scenario: A place is kept for a client that comes later
    Given "firewall" runs and names a channel to "agent", which is not there
    When a new plan starts "agent" with that channel
    Then "agent" and "firewall" exchange a message
    And "firewall" was not restarted

  @I-C5 @waits-code
  Scenario: A running brick gets no new channel
    Given "firewall" runs and has no channel to "agent"
    When a new plan names "firewall" unchanged and gives "agent" a channel to it
    Then the plan is refused because "firewall" already runs

  @I-C3 @waits-monitor
  Scenario: Rubbish in a channel does not stop the other end
    Given a channel between "firewall" and "agent", and an attacker is root in "agent"
    When the attacker fills the channel with random data for one minute
    Then "firewall" still runs and still filters its other channels
