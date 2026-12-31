Feature: Devices (clause D)
  A device reaches what its brick reaches and nothing else, and nobody can take it away.

  @I-D1 @I-D7 @waits-hardware
  Scenario: A device cannot write into a neighbour's memory
    Given brick "neighbour" holds a network card, and an attacker is root in it
    When the attacker tells the card to write to an address of brick "agent"
    Then the memory of "agent" is unchanged
    And the IOMMU has logged a fault for that card

  @I-D7 @waits-code
  Scenario: The entry of a device leaves no way around the tables
    Given brick "agent" with its tables and a network card
    When the entry for the card in the IOMMU is made
    Then it points to the same tables that the cores of "agent" use
    And its domain number is used by no other brick
    And requests marked as translated, port I/O and system management messages are refused
    And no address range is excluded

  @I-D2 @waits-hardware
  Scenario: A device cannot interrupt a neighbour's cores
    Given an attacker is root in brick "neighbour" and holds a network card
    When the attacker makes the card send an interrupt to a core of brick "agent"
    Then "agent" has counted no new interrupt
    And it does count one when interrupt remapping is switched off

  @I-D3 @waits-hardware
  Scenario: The next holder of a graphics card finds nothing in it
    Given brick "first" has filled the memory of a graphics card with a known pattern
    When "first" ends and the next plan gives the card to brick "second"
    Then "second" does not find the pattern in the memory of the card
    And it does find it when the reset is left out

  @I-D4 @waits-code
  Scenario: A device that shares its IOMMU group is not handed out alone
    Given a network card in one IOMMU group with a disk controller
    When a plan gives only the network card to brick "agent"
    Then the plan is refused and names the disk controller

  @I-D5 @waits-code
  Scenario: Registers of two devices in one page are not handed out
    Given a device whose registers share a page with those of another device
    When a plan gives only the first device to brick "agent"
    Then the plan is refused and names the other device

  @I-D6 @waits-code
  Scenario: A device that a running brick holds stays with it
    Given brick "agent" runs and holds the graphics card
    When a new plan names "agent" unchanged and gives the card to brick "second"
    Then the plan is refused because "agent" holds the graphics card
    And "agent" still holds it
