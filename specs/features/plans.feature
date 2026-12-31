Feature: Signed plan (clause S)
  Only what the current signed plan names runs, from power-on to the last brick.

  @I-S1 @I-S4 @I-S7 @runs
  Scenario: A correct newer plan is accepted
    Given plan 42 is the last one accepted
    And plan 43 is signed, complete and for this machine and monitor
    When the machine starts with that plan
    Then plan 43 is accepted and recorded
    And its bricks run, each on its own cores and with its own memory

  @I-S7 @runs
  Scenario: The largest plan is accepted
    Given a machine with 32 cores and a plan with 32 bricks and 256 regions, each with a program
    When the machine starts with that plan
    Then the plan is accepted

  @I-S1 @runs
  Scenario: A plan that another program wrote is read as it was meant
    Given the file "plan-43.bin", which was written without any code of this project
    When the machine starts with that plan
    Then plan 43 is accepted and recorded
    And "control" runs on cores 1 to 2 with 0x200000 bytes at 0x2000000

  @I-S1 @runs
  Scenario Outline: A plan that is not exactly what was signed is refused
    Given a signed plan that would be accepted
    And <change>
    When the machine starts with that plan
    Then no brick runs because <reason>

    Examples:
      | change                                      | reason                                                 |
      | one byte of the plan is changed             | the signature is not valid                             |
      | the signature is removed                    | the signature is not valid                             |
      | it is signed with a key nobody knows        | the signature is not valid                             |
      | one byte of the first program of "agent" is changed | the program of "agent" is not what the plan names    |

  @I-S1 @I-S11 @runs
  Scenario Outline: A monitor without a real key accepts nothing
    Given a signed plan that would be accepted
    And a monitor whose key is <key>, and a plan that such a key accepts from anybody
    When the machine starts with that plan
    Then no brick runs because this monitor has no usable plan key

    Examples:
      | key       |
      | all zeros |
      | the one   |

  @I-S2 @waits-monitor
  Scenario: A brick finds only what its plan names
    Given a machine with two network cards, and a plan that gives "agent" one of them
    When "agent" lists its devices, memory and cores
    Then the list is what the plan names and nothing else

  @I-S3 @runs
  Scenario Outline: At boot the newest acceptable plan wins
    Given plan 41 was the last one accepted
    And plan <first> in the first place on disk and plan <second> in the second
    When the machine starts
    Then the bricks of plan 42 run
    And plan 42 is recorded

    Examples:
      | first | second |
      | 41    | 42     |
      | 42    | 41     |

  @I-S3 @waits-monitor
  Scenario: A plan left by an ordinary brick is ignored
    Given brick "agent" is not the control brick
    When "agent" leaves a valid newer plan in its memory and ends
    Then the plan in force has not changed

  @I-S4 @waits-code
  Scenario Outline: An old plan does not come back
    Given plan 42 is the last one accepted
    When the control brick hands over plan <number>, correctly signed
    Then the plan is refused because it is not newer than plan 42

    Examples:
      | number |
      | 41     |
      | 42     |

  @I-S4 @I-S5 @runs
  Scenario: The last plan is remembered without power
    Given plan 42 is in force
    When the power is cut and the disk is put back to the state with plan 41
    And the machine starts
    Then no brick runs because it is not newer than plan 42

  @I-S4 @runs
  Scenario: Another plan with the number of the last one is refused
    Given plan 42 is in force
    When the power is cut and another plan 42 is on the disk
    And the machine starts
    Then no brick runs because it is not newer than plan 42

  @I-S4 @I-S5 @runs
  Scenario: The last plan starts again after a power cut
    Given plan 42 is in force
    When the power is cut
    And the machine starts
    Then the bricks of plan 42 run

  @I-S5 @runs
  Scenario: Without a record nothing starts
    Given a signed plan that would be accepted
    And a machine whose TPM has been cleared
    When the machine starts with that plan
    Then no brick runs because the TPM has no record of the last plan

  @I-S5 @runs
  Scenario: When nobody knows whether the record was written nothing starts
    Given plan 42 is the last one accepted
    And plan 42 in the first place on disk and plan 43 in the second
    And a machine whose TPM fails once while it takes a new record
    When the machine starts
    Then no brick runs because the TPM did not take the record

  @I-S6 @waits-monitor
  Scenario Outline: The control brick comes back after a bad handover
    Given plan 42 is in force
    When the control brick ends and leaves <what>
    Then the control brick runs again, from plan 42
    And no other brick was restarted

    Examples:
      | what                         |
      | nothing                      |
      | a plan with a bad signature  |
      | a plan for another machine   |

  @I-S7 @runs
  Scenario Outline: A plan with one thing wrong changes nothing
    Given plan 42 is in force
    And the power is cut, plan 43 is on the disk too, and it <problem>
    When the machine starts again
    Then plan 43 is refused because <reason>
    And plan 42 is still in force

    Examples:
      | problem                            | reason                                             |
      | names another machine              | it is for another machine                          |
      | asks for more memory than there is | memory of "agent" is not usable memory             |
      | misses one of its programs         | the program of "agent" is not what the plan names  |
      | does not start the control brick   | it starts no control brick                         |
      | has a program larger than its memory | the program of "agent" is not what the plan names |
      | has a brick without memory         | "agent" has no memory |
      | needs more tables than there are   | there are too few tables for the memory of "agent" |

  @I-S8 @waits-monitor
  Scenario: A control brick that comes back gets what it had and no more
    Given the control brick had 2 GB, a network card and a channel to "firewall"
    When it ends without a plan and is started again
    Then it has the same 2 GB, the same card and the same channel, and nothing else

  @I-S9 @waits-monitor
  Scenario: A new plan describes the whole machine
    Given "firewall", "agent" and "old" run
    When a new plan names "firewall" unchanged, changes "agent" and does not name "old"
    Then "firewall" was not restarted
    And "agent" runs as the new plan says
    And "old" has ended

  @I-S9 @waits-monitor
  Scenario: A brick that ended by itself does not block a plan
    Given "agent" has ended by itself
    When a new plan names "agent" unchanged and starts "second"
    Then "second" runs
    And "agent" stays down

  @I-S10 @waits-monitor
  Scenario Outline: A power cut during a change leaves a machine that starts
    Given plan 42 is in force and plan 43 is being installed
    When the power is cut <moment>
    Then the machine starts with plan 42 or with plan 43, complete

    Examples:
      | moment                                   |
      | while plan 43 is written to disk         |
      | after the control brick has ended        |
      | just before the record is written        |
      | just after the record is written         |

  @I-S11 @runs
  Scenario: A brick cannot rename the machine
    Given a monitor for the machine "box-1"
    And the name on the disk is changed to "box-2", next to a plan for "box-2"
    When the machine starts with that plan
    Then no brick runs because it is for another machine

  @I-S11 @runs
  Scenario: A brick cannot give the monitor another key
    Given a monitor that contains the plan key of the owner
    And another key is put on the disk, next to a plan signed with that key
    When the machine starts with that plan
    Then no brick runs because the signature is not valid

  @I-S12 @waits-monitor
  Scenario: The control brick knows which plan is in force
    Given plan 43 was refused and plan 42 is in force
    When the control brick runs again
    Then it reports plan 42

  @I-S13 @runs
  Scenario Outline: A monitor refuses a plan that is not for it
    Given a signed plan that <problem>
    When the machine starts with that plan
    Then no brick runs because <reason>

    Examples:
      | problem                 | reason                    |
      | names another monitor   | it names another monitor  |
      | names no monitor        | it names another monitor  |
      | says process mode       | the mode is not partition |
      | does not say which mode | the mode is not partition |

  @I-S13 @waits-monitor
  Scenario: A new monitor takes over
    Given monitor 5 with plan 42 is in force
    When the control brick hands over plan 43, which names monitor 6
    Then all bricks have ended before the machine restarts
    And monitor 6 runs with the bricks of plan 43

  @I-S13 @waits-monitor
  Scenario: A new monitor that is not what the plan names ends nothing
    Given monitor 5 with plan 42 is in force
    When plan 43 names monitor 6 and one byte of monitor 6 is changed
    Then plan 43 is refused
    And only the control brick was restarted

  @I-S14 @waits-hardware
  Scenario: Somebody else can see what was started
    Given a machine that runs plan 42
    When a remote party asks the TPM for a signed report
    Then the report matches the monitor, plan 42 and its programs
    And it still matches after a brick has tried to change the record

  @I-S15 @waits-monitor
  Scenario: A stolen plan key does not bring back an old monitor
    Given monitor 5 is in force and says that 4 is the lowest that may run
    And a thief signs a newer plan that names monitor 3
    When the machine is restarted with that plan
    Then monitor 3 starts no brick

  @I-S16 @waits-hardware
  Scenario Outline: A new monitor that does not accept its plan gives way to the old one
    Given monitor 5 with plan 42 is in force
    When plan 43 names monitor 6, and monitor 6 <problem>
    Then the machine runs monitor 5 with plan 42 again
    And handing over plan 43 again does not restart the machine

    Examples:
      | problem                   |
      | refuses plan 43           |
      | hangs before it accepts   |

  @I-S17 @waits-monitor
  Scenario: A stolen plan key stops working after it is replaced
    Given a new monitor with a new plan key is in force
    When a plan signed only with the old key is handed over
    Then the plan is refused because of its signature
    And the old monitor starts no brick

  @I-S17 @runs
  Scenario Outline: A record of another key needs both signatures
    Given a monitor with a new plan key, and a record of plan 42 for the old key
    And plan 7 is signed with <keys>
    When the machine starts with that plan
    Then plan 7 is <answer>

    Examples:
      | keys             | answer                                             |
      | both keys        | accepted                                           |
      | only the new key | refused because the old plan key has not signed it |
      | only the old key | refused because the signature is not valid         |

  @I-S17 @waits-monitor
  Scenario Outline: A new plan key needs both keys once
    Given monitor 5 with the old plan key is in force, and monitor 6 has a new one
    When a plan that names monitor 6 is signed with <keys>
    Then monitor <number> is in force after the restart

    Examples:
      | keys             | number |
      | both keys        | 6      |
      | only the old key | 5      |

  @I-S18 @waits-monitor
  Scenario: The wrong monitor starts the right one
    Given monitor 6 with plan 43 is in force
    When the firmware starts monitor 5
    Then monitor 5 starts no brick
    And monitor 6 runs with the bricks of plan 43

  @I-S19 @runs
  Scenario: Two bricks with one name are refused
    Given a signed plan in which two bricks are called "agent"
    When the machine starts with that plan
    Then the plan is refused because the name "agent" is there twice

  @I-S19 @I-C1 @waits-code
  Scenario Outline: A plan that uses something twice is refused
    Given a signed plan that would be accepted
    When <change> and the plan is signed again and checked
    Then the plan is refused because <reason>

    Examples:
      | change                                      | reason                                |
      | "agent" and "firewall" both name the card   | the card is given twice               |
      | "agent" names a channel to "agent"          | a channel needs two different bricks  |
