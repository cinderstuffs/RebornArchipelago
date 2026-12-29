# RebornAP: connects Pokémon Reborn to the Archipelago "Pokemon Reborn Client" (protocol: see client.py).
# Install: copy this file into <Reborn>/patch/Mods/ (loaded by Scripts/ScriptLoader.rb after the game scripts).
#
# Location key: "map:event:page:command" of the event command that gives the vanilla item (data/checks.json
# "game_keys").
require 'socket'
require 'json'

class PokemonGlobalMetadata # saved with the game
  attr_accessor :ap_item_index     # index of the next AP item to give
  attr_accessor :ap_location_keys  # "map:event:page:command" => true
  attr_accessor :ap_checked        # location ids, or keys when collected offline
  attr_accessor :ap_seed
  attr_accessor :ap_story_gates
  attr_accessor :ap_withheld       # badge indexes of the leaders beaten whose story effects wait for the badge
  attr_accessor :ap_fights_won     # badge indexes
  attr_accessor :ap_gym_story      # badge index => the gym's own story value
  attr_accessor :ap_railnet_return # [map, x, y, direction]
  attr_accessor :ap_railnet_notice
  attr_accessor :ap_magician_met
  attr_accessor :ap_masks_done     # STORY_MASKS keys lifted
  attr_accessor :ap_titania_story  # Titania's own V184 E13 Story (TITANIA_EVENTS)
  attr_accessor :ap_celebi_met
  attr_accessor :ap_past           # :city / :projects during a trip with Celebi (CELEBI), nil in the present
  attr_accessor :ap_projects       # the PROJECTS paid in the present, during a trip
end

module RebornAP
  HOST = "127.0.0.1"
  PORT = 47630
  PROTOCOL_VERSION = 7
  RETRY_SECONDS = 3
  LOG_FILE = "RebornAP.log"
  BADGE_NAMES = ["Volt Badge", "Canopy Badge", "Cocoon Badge", "Omen Badge", "Blight Badge", "Rime Badge",
                 "Standard Badge", "Millennium Badge", "Eclipse Badge", "Strike Badge", "Cinder Badge", "Gravity Badge",
                 "Suspension Badge", "Amaranth Badge", "Alloy Badge", "Torrent Badge", "Geode Badge", "Treasure Badge"]
  # Leaders for story_gates badge / both, by badge index:
  # - event: [map, event] of the fight; switch: the story switch it sets after the fight
  # - point: when the gym opens in the story
  # - after: what the event sets after a win, [[:switch / :var, id, value]...]
  # - door: [map, event, open page, locked page] of the gym door the switch locks, or nil
  # - fight: the fight pages; win: the page after a win
  # - triggers: events of the same map that start the fight
  # - gym, when the gym has its own story steps (gym_view): [maps or [map, event], default value, value from which the
  #   steps go on after the win, optional [[:switch / :var, id]...] that read unset there]
  # - notice: message shown when the badge arrives once the point is reached
  # - shared: the event's other pages are another fight's or story steps (leader_at, leader_pages)
  Leader = Struct.new(:event, :switch, :point, :after, :door, :fight, :win, :triggers, :gym, :notice, :shared) do
    def story_var = after.find { |kind, _, _| kind == :var }

    def after_value(kind, id) = after.find { |k, i, _| k == kind && i == id }&.last
  end
  HELD_GATES = ["badge", "both"].freeze # story_gates where a win without the badge is held back
  RADOMUS = 7
  SAMSON = 9
  FIORE_MANSION = 362
  TERRA = 11
  CIEL = 12
  ADRIENN = 13
  TITANIA = 14
  AMARIA = 15
  HARDY = 16
  SAPHIRA = 17
  # leaders whose event goes on talking after the badge line (@win_scene)
  WIN_SCENES = [ADRIENN, TITANIA, HARDY].freeze
  # V339 E16 Story from Adrienn's call in North Obsidia Ward (527 ev75), once Devon Corp is done
  DEVON_DONE = 45
  LEADERS = {
    # Julia: S62 First Badge, S61 Gym Open
    0 => Leader.new([351, 1], 62, -> { $game_switches[61] }, [[:switch, 62, true]], nil, [0], 1, []),
    # Florinia: S64 Second Badge, V56 E2 Story, S586 Pulse App, S592 PULSE 5, V77 E3 Story; door of the Onyx Trainers'
    # School
    1 => Leader.new([127, 2], 64, -> { $game_variables[56] >= 19 },
                    [[:switch, 586, true], [:switch, 592, true], [:var, 77, 1], [:switch, 64, true]], [125, 2, 0, 1],
                    [0], 1, []),
    # Shelly: S134 Fourth Gym Done, V92 E4 Story
    2 => Leader.new([182, 101], 134, -> { $game_variables[92] >= 18 }, [[:var, 92, 19], [:switch, 134, true]], nil,
                    [0], 1, []),
    # Shade: S139 Fifth Badge (starts RAILNET_SCENE), V104 E5 Story. Page 1 is an autorun, page 2 is empty
    3 => Leader.new([197, 30], 139, -> { $game_variables[104] >= 28 }, [[:switch, 139, true]], nil, [0], 2, []),
    # Aya (page 0 is Fern's fight): S179 Seventh Badge, V118 E7 Story
    4 => Leader.new([224, 2], 179, -> { $game_variables[118] >= 12 }, [[:switch, 179, true], [:var, 118, 16]], nil,
                    [0, 1], 2, [], [[223, 224, [209, 87]], 15, 16]),
    # Serra: S207 Eighth Badge, V748 E8 Escort Bandaid, V123 E8 Story, V149 E9 Story, S254 Ninth Badge. Gym: the salon
    # (239), the Mirror Arena (506), El and Bennett (271)
    5 => Leader.new([506, 55], 207, -> { $game_variables[748] >= 13 || $game_variables[123] >= 14 },
                    [[:switch, 207, true], [:var, 123, 22]], nil, [0], 1, [],
                    [[506, [239, 19], [239, 20], [239, 25], [239, 26], [239, 27], [239, 32], [239, 33], [271, 186],
                      [271, 187], [271, 188], [271, 189], [271, 191], [271, 192]], 18, 19, [[:var, 149], [:switch, 254]]],
                    "Word is that the Spinel Town PokéMart has reappeared in the Chrysolia Region."),
    # Noel (fight on page 2): S254 Ninth Badge, S504 Get outta here, V149 E9 Story. Gym: the cove (Noel, Anna, Shelly)
    6 => Leader.new([232, 12], 254, -> { $game_variables[149] >= 18 },
                    [[:switch, 504, false], [:switch, 254, true], [:var, 149, 19]], nil, [2], 3, [],
                    [[[232, 11], [232, 12], [232, 13]], 18, 18]),
    # Radomus (page 1: autorun started by the tiles ev39/44-46): S283 Tenth Badge, V150 E10 Story. Gym: the chess
    # puzzles (maps 313-318), Cain in the castle hall (293 ev20)
    7 => Leader.new([315, 35], 283, -> { $game_variables[150] >= 27 },
                    [[:switch, 283, true], [:var, 150, 42]], nil, [0, 1], 2, [39, 44, 45, 46],
                    [[313, 314, 315, 316, 317, 318, [293, 20]], 40, 41]),
    # Luna (Agate City Checkpoint): S422 11th Badge, S435 Sanctum Chains
    8 => Leader.new([350, 2], 422, -> { $game_switches[435] }, [[:switch, 422, true]], nil, [0], 1, []),
    # Samson (Big Top, page 2 is Ciel's fight): S460 12th badge, V173 E12 Story (10: Titania's Battle Pass). Gym: the
    # Ringmaster (356 ev42), Alistasia (356 ev50), Samson backstage (357 ev16); V184 E13 Story, S499 13th Badge, V193
    # E14 Story
    9 => Leader.new([356, 43], 460, -> { $game_variables[173] >= 10 }, [[:switch, 460, true], [:var, 173, 13]], nil,
                    [0], 1, [], [[[356, 42], [356, 43], [356, 50], [357, 16]], 10, 13,
                                 [[:var, 184], [:switch, 499], [:var, 193]]],
                    nil, true),
    # Ciel: ciel_gate
    # Adrienn (Coral Gym): S651 16th Badge, V339 E16 Story (46: ready to fight, 48: tickets at Grandview Station, 591
    # ev6). Gym: the gym and the volunteers of Adrienn's errand, who count on the same variable (50 to 65)
    13 => Leader.new([613, 7], 651, -> { $game_variables[339] >= DEVON_DONE }, [[:switch, 651, true], [:var, 339, 48]],
                     nil, [0], 1, [],
                     [[613, [53, 10], [117, 62], [520, 88], [524, 80], [527, 76], [528, 33], [530, 94], [531, 3], [535, 4],
                       [543, 42], [548, 17], [551, 18], [559, 16], [570, 2], [594, 5]], 45, 48]),
    # Titania (Never After; page 1: with Taka): S656 17th Badge, S786 he's dead jim (7th Street), S2020 Arc is 2 busy 2
    # mega (Nightclub), V381 E17 Story (14: Fiore Arena). Gym: 1R253 / 2R400 Scrap and the Castle at Wit's End
    14 => Leader.new([702, 5], 656, -> { $game_variables[339] >= DEVON_DONE },
                     [[:switch, 656, true], [:switch, 786, false], [:switch, 2020, false], [:var, 381, 14]], nil,
                     [0, 1], 2, [], [[698, 699, 700, 701, 702, [663, 173], [666, 16], [666, 21]], 0, 14]),
    # Amaria (Fiore Arena; pages 0-7 and the maze follow V381 E17 Story, page 9: with Taka): S657 18th Badge. V381 stays
    # where it is: nothing after her reads it
    15 => Leader.new([679, 1], 657, -> { $game_variables[339] >= DEVON_DONE }, [[:switch, 657, true]], nil, [8, 9], 10,
                     [], nil, nil, true),
    # Hardy (Agate Arena): S658 19th Badge, V391 E18 Story (59: the raid on Agate City is over, 763 ev163; 60: beaten, 61:
    # end of his words). Gym: 739, 740
    16 => Leader.new([740, 3], 658, -> { $game_variables[391] >= 59 }, [[:switch, 658, true], [:var, 391, 61]], nil,
                     [0], 1, [], [[739, 740], 59, 60]),
    # Saphira (Labradorra Gym): S659 20th Badge, V475 E19 Story (30: the siege of Labradorra City is over, 775 ev11; 31 to
    # 100: the tournament; 104: Saphira beaten; 105: her chest, 780 ev91-92, gives the badge; 109: Terra beaten, 778
    # ev49). Not opened by open_story_gates: the player chooses at the arena's doors (arena_pages)
    17 => Leader.new([780, 93], 659, -> { $game_variables[475] >= 30 }, [[:switch, 659, true], [:var, 475, 109]], nil,
                     [0], 1, [], [[768, 769, 770, 771, 776, 777, 778, 779, 780, [414, 50], [414, 51]], 30, 109]),
  }
  E19_STORY = 475
  SAPHIRA_CHEST = 105
  ARENA_DONE = 109
  # Labradorra Arena: its doors in the city (page 0 / 1: to the lobby before / after the tournament starts, "Locked." from
  # ARENA_DONE), the lobby's front exit (page 1: open) and the tiles behind it, to the city (page 0, on S2127 Open Arena:
  # only set by Terra's words in 778 ev64 when the player comes back from the gym before beating Saphira, E19 Story 101
  # to 103), the exit to Victory Road (there from ARENA_DONE)
  ARENA_DOORS = [[414, 50], [414, 51]].freeze
  ARENA_FRONT = [[768, 10], [768, 11]].freeze
  ARENA_EXIT = [[768, 112], [768, 113]].freeze
  ARENA_BACK = (52..57).map { |id| [778, id] }.freeze
  # hidden items of the gym, on both of its maps (S1071-S1073)
  ARENA_ITEMS = [1071, 1072, 1073].freeze
  ARENA_TEXT = "The tournament is being held inside. Where do you want to go?"
  ARENA_CHOICES = ["Enter the tournament", "Go to Victory Road", "Cancel"].freeze
  # Back exit of the arena (778 ev59): on its first crossing (self switch A) it resets Victory Road's puzzles
  VICTORY_ROAD_EXIT = [778, 59].freeze
  VICTORY_ROAD = 781
  # [map, event] => badge index: reads the leader's switch as off while its fight is kept (Yureyu Power Plant's lights,
  # Factory field; Victoria's advice on Amaria at the entrance of Fiore Gym)
  FIGHT_VIEW = { [197, 4] => 3, [198, 3] => 3, [198, 16] => 3, [678, 3] => AMARIA }
  # Vanhanen Castle: its doors fade in to CASTLE_DARK once S283 is on. CASTLE_REOPENED: V159 E11 Story
  CASTLE_MAPS = [292, 293, 313, 314, 315, 316, 317, 318]
  CASTLE_DARK = [-187, -187, -119, 187]
  CASTLE_REOPENED = 5
  # [map, event] of a gym's steps => when it leaves them (293 ev20 Cain; V159 E11 Story)
  GYM_LEAVE = { [293, 20] => -> { real_var(159) >= 1 } }
  # Elias: map 293 ev26, autorun on S456 Freeze protect & S283
  ELIAS_SALON = [293, 14] # map, first row past the entrance hall
  ELIAS_SWITCH = 456
  # V193 E14 Story (Blake's fight: 30), S520 14th Badge (Terra), S581 15th badge (Ciel)
  CALCENON_LATER = [[:var, 193, 0], [:switch, 520, false], [:switch, 581, false]].freeze
  # Values the events read instead of the real ones (gym_value) while a mask is on:
  # - events: maps or [map, event]; values: [[:switch / :var, id, value read]...]
  # - done: off while it holds (nil: never); left: off for good once it holds and the player is off that map (latched in
  #   ap_masks_done)
  STORY_MASKS = {
    # Aya on Ametrine Mountain 2F (map 390 ev25 sets E13 Story 6): S483 Avalugg Clear sends these entrances to map 364
    aya: { events: [[358, 238], [361, 1], *(12..18).map { |e| [366, e] }, *(2..8).map { |e| [375, e] }],
           values: [[:switch, 483, false]], done: -> { real_var(184) >= 6 } },
    # maps 413 Calcenon City, 418 Calcenon Checkpoint, 419 Calcenon Gym; S499 13th Badge (Charlotte). S656 17th Badge
    # and S657 18th Badge: Saphira and Charlotte at the east exit (413 ev84-86)
    calcenon: { events: [413, 418, 419], values: [*CALCENON_LATER, [:switch, 656, false], [:switch, 657, false]],
                left: 419, done: -> { real_switch(499) } },
    # map 417 Anna's house; 417 ev15 self switch A: her HM06 Dive scene seen
    anna: { events: [417], values: CALCENON_LATER, left: 417,
            done: -> { masks_done.include?(:calcenon) && $game_self_switches[[417, 15, "A"]] } },
    # S581 15th badge: last page of the people there after Charlotte (413 ev51, 63, 66, 82, 417 ev14, 16). S656 17th
    # Badge, S657 18th Badge: 413 ev84-86, 417 ev23. After calcenon and anna, which read S581 off: the first value wins
    calcenon_left: { events: [413, 417], values: [[:switch, 581, true]],
                     done: -> { !real_switch(656) && !real_switch(657) } },
    # Calcenon Checkpoint attendant (418 ev8), who repairs the Route 3 stairway (S486 Checkpoint) once S499 is on
    stairway: { events: [[418, 8]], values: [[:switch, 499, true]] },
    # Grand Hall city projects (38 ev37): one more offered after each of S656 17th Badge (page 3) and S657 18th Badge
    # (page 5). All three from Adrienn's S651 (page 1), so that the checks behind them do not depend on the order
    projects: { events: [[38, 37]], values: [[:switch, 656, true], [:switch, 657, true]] },
    # Agate Circus Cotton Candy seller (355 ev29): the free one (a check) on S2151, set by the Ringmaster's first talk
    # (355 ev76 page 0, gone from V173 E12 Story 5), which the story does not need: always free (user's choice)
    cotton_candy: { events: [[355, 29]], values: [[:switch, 2151, true]] },
    # Samson backstage (357 ev16): E14 Story 30 is his page 6, without a sprite; his challenge goes through 357 ev15
    # (samson_challenge). Before samson: the first value of a variable wins, over the arena's gym view as well
    samson_pause: { events: [[357, 16]], values: [[:var, 193, 30]], done: -> { !samson_away? } },
    # Ciel backstage (357 ev36: page 0 her "Yes", V276 E15 Story 37; page 1 autorun after her win, 39): no page while
    # Samson's scene after Ametrine City (357 ev21) is due, which brings its own Ciel (ev7). Not for the whole Glitch
    # World's time (user's choice 2026-12-08): her "Yes" stays once she gave the Battle Pass 3, which glitch_pass holds
    ciel_pause: { events: [[357, 36]], values: [[:var, 276, 0]],
                  done: -> { !ametrine_scene_due? || real_var(276) >= 39 } },
    # Samson backstage (357 ev16): pages 0-1 his "Yes" (E12 Story 12, then his fight in the arena), page 2 Terra's scene
    # after his win (sets 14), pages 4-6 on V184 E13 Story 5 (Titania at Celestinine Cascade), S499 13th Badge, V193 E14
    # Story 30 (end of Ametrine City)
    samson: { events: [[357, 16]], values: [[:var, 184, 0], [:switch, 499, false], [:var, 193, 0]], left: 357,
              done: -> { real_var(173) >= 14 } },
    # Big Top arena (356 ev43): page 0 Samson's fight (E12 Story 12), page 2 Ciel's (V276 E15 Story 38, from her "Yes"
    # backstage), page 3 after her win (39)
    arena: { events: [[356, 43]], values: [[:var, 276, 0]],
             done: -> { fight_won?(SAMSON) || real_var(276) < 39 } },
    # Fiore Mansion 362: from V276 E15 Story 32 (Solaris' scene at Celestinine Cascade, 359 ev6), Titania (ev37, her
    # HM03 Surf on S460, sets her E13 Story 4) goes to an empty page and the mansion fight (ev40, autorun, Florinia ev41)
    # moves the player to the copy 508 (S579 Fiore Fissure). Also Titania's journal (ev36), the Celestinine Cascade door
    # (359 ev6) and the back door (509 ev5), whose pages on 31-32 land the player in the mansion
    titania: { events: [[362, 36], [362, 37], [362, 40], [362, 41], [359, 6], [509, 5]], values: [[:var, 276, 0]],
               left: 362,
               done: -> { titania_story >= 4 } },
    # 357 ev15: page 0 Terra, who runs off in Samson's scene (357 ev16 page 2), page 1 without a sprite; 357 ev21
    # (Samson, page 0 on E14 Story 30): page 1 without a sprite
    terra: { events: [[357, 15]], values: [[:var, 193, 0], [:var, 276, 0]], done: -> { !terra_scene? } },
    terra_samson: { events: [[357, 21]], values: [[:var, 193, 31]], done: -> { !terra_scene? } },
    # 357 ev15, the only way into the Glitch World (map 446): pages 2-3 (Samson) send the player there from V193 E14
    # Story 31 (Samson's scene after Ametrine City, 357 ev21); page 4 (autorun on 44, Terra beaten in the Champion Room
    # 456 ev3) sets 45. V276 E15 Story 2 (Water Treatment Center, 467 ev14): empty page 6; 34 (after the mansion fight):
    # page 7, Ciel's Battle Pass 3 (sets 37). Page 1 (V173 E12 Story 14) has no sprite
    glitch: { events: [[357, 15]], values: [[:var, 173, 14]], done: -> { !glitch_window? || terra_scene? } },
    glitch_pass: { events: [[357, 15]], values: [[:var, 276, 0]],
                   done: -> { !glitch_window? || terra_scene? || ciel_pass_due? } },
    # V215 Glitch variable, shared: the Glitch World's (Route 23 443: 1 to 6 in Terra's scene at the Omen Badge guard,
    # 443 ev11 / ev19 page 0, which sets V193 E14 Story 36; 8 or 6 from Terra's win, Champion Room 456 ev3, sets 44) and
    # the Big Top's (9 Ciel's Battle Pass 3, 357 ev15 page 7; 20 Ciel's win, 357 ev36 page 1). A Big Top value first
    # (badge: Gravity Badge) skips Terra's scene (pages on >= 1 to 6) and opens the tiles behind Terra (456 ev4-5, page
    # 1 on >= 8): read 0 there until then
    glitch_route: { events: [443], values: [[:var, 215, 0]], done: -> { real_var(215) < 9 || real_var(193) >= 36 } },
    glitch_champion: { events: [[456, 4], [456, 5]], values: [[:var, 215, 0]],
                       done: -> { real_var(215) < 9 || real_var(193) >= 44 } },
    # Celestinine Mountain 1F rock (380 ev41, page 1 without it on V184 E13 Story 5): gone
    celestinine_rock: { events: [[380, 41]], values: [[:var, 184, 5]] },
    # Ametrine Mountain 2F: Aya, Hardy and Cain (390 ev25-27, page 0 on E13 Story 5, Aya sets 6) and the tile in front
    # of them (ev24, gone on 5), from Aya's awakening at the Big Top (357 ev3 sets V173 E12 Story 6)
    aya_mountain: { events: (24..27).map { |e| [390, e] }, values: [[:var, 184, 5]],
                    done: -> { real_var(173) < 6 || real_var(184) >= 5 } },
    # Big Top backstage: Aya, Hardy and Cain (357 ev3, ev5, ev13, gone on E12 Story 14), who talk in Terra's scene after
    # Samson's win; E13 Story 6: Aya met on Ametrine Mountain 2F
    aya_joined: { events: [[357, 3], [357, 5], [357, 13]], values: [[:var, 173, 14]],
                  done: -> { real_var(184) < 6 || real_var(173) >= 14 || (terra_scene? && !following?("Aya")) } },
    # Big Top backstage: Samson, Ciel, the Ringmaster (Alistasia) (357 ev11, ev12, ev14: page 0 on V173 E12 Story 6,
    # Aya's awakening; page 1 without a sprite on 10, Titania's Battle Pass), from V184 E13 Story 5, S499 13th Badge or
    # V193 E14 Story 30 (end of Ametrine City, 439 ev157)
    agate_aces: { events: [[357, 11], [357, 12], [357, 14]], values: [[:var, 173, 10]],
                  done: -> { real_var(184) < 5 && !real_switch(499) && real_var(193) < 30 } },
    # Ms. Linda's Igglybuff (Peridot Ward houses, V52 Baby Mug Event): the two Team Meteor grunts next door (65 ev1-2,
    # sets 2) and in her house (64 ev3-4, their fight sets 3) go to an empty page on S134 Fourth Gym Done. Kept in the
    # Reborn City before S479 City Restore, Celebi's past included: her gifts in the restored city need the Igglybuff
    igglybuff: { events: [[64, 3], [64, 4], [65, 1], [65, 2]], values: [[:switch, 134, false]],
                 done: -> { real_switch(CITY_RESTORE) } },
    # Spinel Museum's fossil (241 ev22, on S243 Tanzan Meteor2): the two Team Meteor grunts at the museum by night (241
    # ev20-21, set S242) then in Tanzan Mountain (231 ev44-45, their fight sets S243) go to an empty page on S254 Ninth
    # Badge. Kept after Noel: S242 and S243 are enough to send them away, each on their own empty page
    museum: { events: [[241, 20], [241, 21], [231, 44], [231, 45]], values: [[:switch, 254, false]] },
    # Tanzan Mountain, the three entrances of Tanzan Depths: to 614, or to 617 (broken floor, a dead end) once S740 /
    # S741 / S742 is on. 614 while an item is left there; the switches stay on for the rooms below (616 ev4)
    tanzan_floor: { events: [[260, 5], [260, 6], [260, 7]],
                    values: [[:switch, 740, false], [:switch, 741, false], [:switch, 742, false]],
                    done: -> { !items_left?(FLOOR_ITEMS) } },
    # Nightclub, Arclight (826 ev8): page 2 (S708, Felicia of Apophyll Academy asks for his autograph) gives it, then
    # self switch A; pages 4-5 (V160 7th St Pokemon Resc >= 25, the five Pokemon returned: his Mega-Z Ring; 26 after it)
    # hide it. V160 reads below 25 until he gave it: Felicia also takes an autograph found elsewhere
    arc_autograph: { events: [[826, 8]], values: [[:var, 160, 20]],
                     done: -> { !real_switch(708) || $game_self_switches[[826, 8, "A"]] } },
    # Ace (765 ev99): page 0 autorun without condition, page 1 empty on S733 16 Set-up. Map 765 is entered from the Big
    # Top (357 ev2 / ev37, on S581 15th badge) and from Devon Corp (628 ev63-65)
    ace: { events: [[765, 99]], values: [[:switch, 733, true]], done: -> { real_switch(581) } },
  }.freeze
  STORY_MASK_EVENTS = STORY_MASKS.flat_map { |key, mask| mask[:events].map { |e| [e, key] } }
                                 .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }.freeze
  # Big Top backstage: [map, event, pages] of Samson's talks on 357 ev15 that end with his challenge (pages 2-3 when
  # "No" leaves the player there, 5, 8), and of his challenge (357 ev16)
  SAMSON_SPOT = [357, 15, [2, 3, 5, 8]].freeze
  SAMSON_CHALLENGE = [357, 16, [0, 1]].freeze
  # speaker of the challenge's first line ("SAMSON: Hm? You want to challenge me?"), left out when it goes on from a talk
  SAMSON_NAME = "SAMSON: "
  # Big Top backstage scenes => page: Ciel's Battle Pass 3 (357 ev15 page 7), Samson's scene after Ametrine City (357
  # ev21 page 0). Both walk their actors in from the door with the empty events BACKSTAGE_ACTORS (at 4,10 and 5,10) and
  # leave them where they end
  BACKSTAGE_SCENES = { [357, 15] => 7, [357, 21] => 0 }.freeze
  BACKSTAGE_ACTORS = [6, 7].freeze
  # The scene's Ciel (ev7) leaves with its last command for 357 ev22, who stands for her from E14 Story 31 but has no
  # sprite from V276 E15 Story 2 (Water Treatment Center, 467 ev14)
  AMETRINE_SCENE = [357, 21].freeze
  AMETRINE_CIEL = 7
  # Titania's events, on her own E13 Story (Aya's chain sets the same variable: 390 ev25, 6): Fiore Mansion 362 ev37
  # (her HM03 Surf, sets 4), ev36 (her journal), Celestinine Cascade 359 ev28 (her scene with Amaria, sets 5), ev27
  # (Amaria), ev56
  TITANIA_EVENTS = [[362, 36], [362, 37], [359, 27], [359, 28], [359, 56]].freeze
  E13_STORY = 184
  # Avalugg of Ametrine Mountain 2F (map 432, reached by Dive from map 390); S483 Avalugg Clear
  AVALUGG = [432, 1]
  AVALUGG_CLEAR = 483
  LEADER_EVENTS = LEADERS.to_h { |n, leader| [leader.event, n] }
  LEADER_AFTER = LEADERS.values.flat_map(&:after).uniq.freeze
  LEADER_TRIGGERS = LEADERS.flat_map { |n, leader| leader.triggers.map { |e| [[leader.event[0], e], n] } }.to_h
  LEADER_DOORS = LEADERS.select { |_, leader| leader.door }.to_h { |n, leader| [leader.door[0, 2], n] }
  # a map (all its events) or [map, event] => badge index of the gym whose own steps it follows
  GYM_EVENTS = LEADERS.select { |_, leader| leader.gym }.flat_map { |n, leader| leader.gym[0].map { |m| [m, n] } }.to_h
  # [map, event] => [badge index, first line of a box => box said instead] while a gym's steps remain (gym_text).
  # 239 ev19: Serra in her house
  GYM_TEXTS = {
    [239, 19] => [5, {
      "Honestly, all we can do might be to hope that it" => "Then again, you already carry the Rime Badge, don't you?",
      "As it is, you're welcome to stay here until the" =>
        "In that case, the PokéMart has no reason to stay on my roof. You should find it in the Chrysolia Region.",
    }],
  }
  # Railnet cutscene: map 196 ev26, autorun on S139. It ends with a transfer to Shade (map 197), whose autorun sets
  # RAILNET_SHADE. RAILNET_SPOT: where Shade's fight leaves the player
  RAILNET_SCENE = [196, 26]
  RAILNET_SPOT = [26, 9]
  RAILNET_SHADE = [197, [[:var, 107, 3], [:switch, 156, false], [:switch, 2116, true]]]
  RAILNET_LEADER = 3
  RAILNET_NOTICE = "Word is that Cain is waiting for you at the entrance of Jasper Ward."
  # [map, x range, y]: the row above the tiles that set V107 E6 Story 3 -> 4 (map 130 ev24 Cain)
  CAIN_ENTRANCE = [130, 49..55, 37]
  CAIN_STORY = 107
  # Crystal Key (progressive): the nth copy is CRYSTALPLUG<n>, which replaces the previous one
  CRYSTAL_KEY = :CRYSTALKEY
  CRYSTALS = [:CRYSTALPLUG1, :CRYSTALPLUG2, :CRYSTALPLUG3, :CRYSTALPLUG4]
  CRYSTAL_SCRIPT = /\A\s*\$PokemonBag\.pbQuantity\(:CRYSTALPLUG(\d)\)\s*>\s*0\s*\z/
  BALL_KINDS = ["hidden", "item_ball"]
  BADGE_SCRIPT = /\A\s*\$Trainer\.badges\[(\d+)\]\s*=\s*true\s*\z/
  RECEIVED_TEXT = /received|obtained/i
  OWNED_SCRIPT = /\A\s*\$PokemonBag\.pbQuantity\(:(\w+)\)\s*>\s*0\s*\z/
  # Intro Train, Ame: her first Yes/No choice asks for passwords
  AME = [667, 8]
  # the Grand Hall reads them when the starter is chosen
  START_PASSWORDS = ["eeveepls", "vulpixpls", "freestarter"]
  # [map, event] => texts about the vanilla item skipped after a give that was a check, then their Yes / No question
  # answered "No": Iolia Valley crystals, Exp. All of Spinel Town and of Azer (Victory Road center, 25 spirits)
  CHECK_TEXTS = {
    [335, 157] => /\AGreen Crystals can now be activated/,
    [335, 158] => /\ABlue Crystals can now be activated/,
    [343, 3] => /\APurple Crystals can now be activated/,
    [242, 42] => /new models|levelling to the point|\ANifty|turn the EXP All on/,
    [782, 3] => /turn the EXP All on/
  }
  # [item off, item on, S1181 EXP All On] of the Spinel Town event's question
  EXP_ALL = [:EXPALLOFF, :EXPALL, 1181]
  # Repeated give (7th Street Ability Capsule seller, 324 ev12): game keys "<key>", "<key>#2", "<key>#3"
  REPEAT_MARK = "#"
  # Hyde (7th Street trainer) stands on the only tile from which the hidden Exp. Candy XL is picked up, and goes back
  # there at each map load
  HYDE = { event: [325, 4], spot: [29, 12], end_script: "pbTrainerEnd",
           text: "Aight, aight, I'm movin'... Don't harsh my vibe, buddy." }
  # Agate Circus; gone: V391 E18 Story
  MAGICIAN = { map: 355, x: 40, y: 25, direction: 2, sprite: "trchar180", name: "AP Magician", gone: [391, 51],
               sound: "PRSFX- Teleport" }
  MAGICIAN_POKEMON = { x: 41, y: 25, direction: 2, sprite: "pkmn_alakazam", name: "AP Magician Alakazam",
                       step_anime: true, cry: "065Cry" }
  # ev44 the clown trainer Bert, ev106 a wandering Donphan
  MAGICIAN_MOVED = [{ event: 44, x: 42, y: 27, direction: 4 }, { event: 106, x: 42, y: 28 }]
  # Tanzan Depths. The floor of 615 breaks for good (S743 Break Depths 4, 615 ev1): its hidden items left there lie in
  # 616 below, as the game does for the Exp. Candy XL (615 ev23 / 616 ev7, S2057). 615 event => [event id in 616, x, y]
  FALLEN_ITEMS = { 24 => [41, 30, 25], 25 => [42, 33, 23], 26 => [43, 35, 24], 27 => [44, 42, 24], 28 => [45, 38, 22],
                   29 => [46, 34, 25], 30 => [47, 43, 23] }.freeze
  # [616, event] => self switch of the same item in 615, on once taken there
  FALLEN_FROM = FALLEN_ITEMS.to_h { |from, (id, _, _)| [[616, id], [615, from, "A"]] }.freeze
  # map => [map copied from, { event copied => [id of the copy, x, y (none: same tile)] }]. Lapis Water Grid Beryl Grid
  # Key: 468 / 492 dirty water, 491 / 503 clean water (S548 Sewer Cleared)
  COPIED_EVENTS = { 491 => [468, { 50 => [54] }], 503 => [492, { 39 => [43] }], 616 => [615, FALLEN_ITEMS] }.freeze
  # S410: the key's page on it (ball drawn, not taken) is left out of the copies, no event of 503 turns it off for a
  # player who comes in with it on
  LOWER_LEVEL = 410
  # Hidden items of 614, whose floor breaks too (614 ev5, S740 / S741 / S742)
  FLOOR_ITEMS = (6..9).map { |id| [614, id] }.freeze
  # Larvitar puzzles: map => switch once solved (S736 / S737 / S738 LarvitarPuzzle); the rocks are the events "Yum"
  LARVITAR_PUZZLES = { 620 => 736, 619 => 737, 621 => 738 }.freeze
  # Job applications (Applications Applied quest): the game hands out another one at each talk. Once its check is sent,
  # the stacks on the counters ("Take one?", command 5 of page 0) no longer answer, the people talk without giving
  APPLICATION = /APP\z/
  APPLICATION_STACKS = [[82, 1], [101, 7], [167, 3], [355, 64], [369, 8], [517, 14], [548, 10], [587, 7], [611, 4]]
                       .to_h { |map_id, id| [[map_id, id], "#{map_id}:#{id}:0:5"] }.freeze
  # restored map => [pre-restore map, event, page]. The gang member of the restored city sets V155 Magikarp without the
  # Metronome (Lapis Ward on the Aqua side, North Obsidia Ward on the Magma side): same event, give cut out
  RESTORED_GIFTS = { 524 => [80, 165, 1], 527 => [79, 142, 2] }.freeze
  # Coral Lighthouse, Popplio. Command numbers: refused = the give of the "No" branch, accepted = the end of the "Yes"
  # branch, where the same give goes (MOD_EVENTS of tools/export_apworld.py)
  POPPLIO = { map: 610, event: 7, page: 0, refused: 71, accepted: 64 }.freeze
  # common event "Center Clear": removes the partners (Aya)
  CENTER_CLEAR = 10
  # S479 City Restore; restored map => [pre-restore map, x, y]
  CITY_RESTORE = 479
  # Ciel's gate (ciel_gate). In the game, Ace's scene on the way out of the Big Top (765 ev99, once S581 15th badge is on)
  # restores the city: S479, V332 Get ya Kecle on = 1, Fly points. S579 Fiore Fissure: end of the Fiore Mansion fight
  ACE_SCENE = [765, 99].freeze
  CIEL_SWITCH = 581
  FIORE_FISSURE = 579
  KECLEON_QUEST = 332
  RESTORED_FLY = [519, 520, 521, 523, 524, 525, 526, 530, 564].freeze
  RESTORE_NOTICE = "Word is that Reborn City has been completely rebuilt and restored."
  # V362 Taka = 2: Taka comes along (Tourmaline Desert 694 ev1). S878 Lin Knight Taka: the Reshiram route, set by the
  # Castle at Wit's End (698 ev23) in the game
  TAKA = 362
  TAKA_COMES = 2
  TAKA_ROUTE = 878
  # V362 10: Europa's scene (1R253 Scrapyard 693 ev17, autorun on S827 Stalka), Taka stays there; 13: asleep in his train
  # (666 ev16). S829: he joins again in the desert (694 ev1 page 3). S840 Europa isn't here right now: V362 10 to 12
  TAKA_STAYS = 10
  TAKA_ASLEEP = 13
  TAKA_FOLLOWS = 827
  TAKA_WAITS = 829
  EUROPA_AWAY = 840
  TAKA_NAME = "Taka"
  # Castle at Wit's End, Titania's books
  WITS_END = (698..702).freeze
  EUROPA_SCENE = [693, 17].freeze
  # 1R253 Scrapyard: trains of 663 and 692, each a one-way ride, used once. Items: event ids, taken = self switch A.
  # Pit of 663: entered only on the train of ev154, left by a ledge. V370: 0 train at the top, 1 at the bottom, set by the
  # ride and by the entrances from the desert (664 ev8-11) once V371 is 6. The train's top is beside the door from 691.
  # Hill of 663 (ev17 Steel Memory, ev170 Max Repel): entered only on the train of ev35, V364 (1 = used).
  # 692: reached by the train 663 ev100 (V371 1), or from the town (665 ev14) once V374 is 3. V371: 0, 1 ride of 663 ev102
  # (V367 1), 6 arrival in 692 (ev20, autorun below 6) or puzzle skipped (White Shard 663 ev173). V372 to V374: trains of
  # 692 (ev70, ev71, ev91); ev71 closes the side of ev1
  YARD = 663
  YARD_TOP = 692
  PIT_SIDE = 691
  PIT_TRAIN = 370
  PIT_ITEMS = [[YARD, 18], [YARD, 172]].freeze
  HILL_TRAIN = 364
  HILL_ITEMS = [[YARD, 17], [YARD, 170]].freeze
  TOP_TRAIN = 371
  TOP_PUSHED = 367
  TOP_RIDES = [372, 373, 374].freeze
  TOP_ITEMS = [1, 92, 93, 94].map { |id| [YARD_TOP, id] }.freeze
  PRE_RESTORE_FLY = {
    519 => [29, 35, 46],  # Opal Ward
    530 => [37, 35, 34],  # Lower Peridot Ward
    526 => [97, 56, 17],  # Coral Ward
    520 => [36, 36, 25],  # Obsidia Ward
    523 => [130, 34, 15], # Jasper Ward
    525 => [142, 21, 23], # Beryl Ward
    527 => [79, 36, 23],  # North Obsidia Ward ("Grand Stairway" point)
    524 => [80, 19, 56],  # Lapis Ward
    521 => [115, 45, 15]  # Onyx Ward
  }.freeze
  MAGICIAN_TEXTS = {
    intro: ["Ah, a spectator! You're looking at the star of the Big Top's Great Disappearing Act.",
            "Not that there's been much of a show since the police sealed the checkpoint. Nobody gets out of here " \
            "these days.",
            "Nobody but me, that is. My Alakazam can Teleport you to any place you've visited before.",
            "As for coming back... While the city sleeps, the officers at the checkpoint send every traveler to the " \
            "circus. Sooner or later, everyone ends up here."],
    ask_first: "So, shall I make you disappear?",
    ask_again: "Back for another disappearing act?",
    cancel: "Suit yourself. I'll be right here, waiting for my next volunteer.",
    go: "Alakazam, Teleport!",
    tauros: "Alakazam can't make something that big disappear. Get off your Pokémon first, will you?",
    partner: "Alakazam can only send one person at a time. Come back alone!",
    pokemon: "ALAKAZAM: Kazaaam!",
  }
  # Outside the Grand Hall: two trips, and back. :city = Reborn City before S479 City Restore; :projects = the restored
  # city before the Grand Hall projects (PROJECTS), offered once one is paid. present / past: the Opal Ward he stands in,
  # 519 also for :projects; landing: the tile in front of him, the same on both
  CELEBI = { present: 519, past: 29, x: 30, y: 46, direction: 2, sprite: "pkmn_celebi", name: "AP Celebi",
             step_anime: true, cry: "251Cry", landing: [30, 47, 8] }
  CELEBI_TEXTS = {
    first: ["Oh! It's Celebi!",
            "It's playing among the flowers, minding its own business. No one else seems to have noticed it.",
            "When it sees you, it gives you a smile.",
            "It seems to be offering to take you somewhere."],
    again: "Celebi is floating here, humming softly...",
    ask_past: "Travel back to the Reborn City of the past?",
    ask_trip: "Which Reborn City would you like to travel back to?",
    trips: { city: "Before the city's restoration", projects: "Before the donation projects" },
    stay: "Stay in the present",
    waiting: "Celebi is waiting for you.",
    ask_present: "Return to the present?",
  }
  # Donations of the Grand Hall (38 ev37): S652 Railnet Rebuilt, S653 Slums Rebuilt, S679 Azurine rebuilt. Each closes a
  # map of the restored city: Railnet 634, South Obsidia 528, Azurine Island 569 (and the end of Slums B1F 88)
  PROJECTS = [652, 653, 679].freeze
  # The Grand Hall always reads the present: with a project off, 38 ev37 takes a donation of 0 for it (its cost V334-336
  # is down to 0) and counts it again (V337 City upgrades, V279 Adrienn Relationship)
  GRAND_HALL = [38, 764].freeze
  # The maps of a trip, by map tree (MapInfos): leaving them brings the present back. trip => [trees, trees left out].
  # Reborn City (28, interiors included), Yureyu Power Plant (146), Apophyll (15), Citae Astrae (305). :city leaves out
  # the Water Treatment Center and its Water Grids (467), the restored Railnet (633) and the restored Apophyll (561);
  # :projects adds the restored Reborn City (518). PAST_MAPS: the old Grand Gate
  PAST_TREES = { city: [[28, 146, 15, 305], [467, 633, 561]], projects: [[28, 146, 15, 305, 518], []] }.freeze
  PAST_MAPS = [295, 296, 302, 312].freeze

  @socket = nil
  @buffer = String.new
  @read_buffer = String.new(capacity: 65536)
  @next_connect = 0
  @ap_ready = false     # the client is connected to the AP server and sent "init"
  @locations = {}       # "map:event:page:command" => location hash from "init"
  @pending_items = {}   # item index => item hash from "items"
  @resync_needed = false
  @scripts = []         # event scripts being run: [map, event, page, first command, last command, list]
  @vanilla = 0          # > 0 while a vanilla give function runs (its inner pbStoreItem is not a location)
  @sent_map = nil
  @story = nil          # "switches" / "variables" ids from "init" (data/story.json)
  @sent_story = nil
  @passwords = nil      # password => value from "init" (exppercent: Exp_Percent or nil)
  @check_event = nil    # [map, event] of the running event once one of its gives sent a check (CHECK_TEXTS)
  @collected = false    # the running script's give sent a check (skip_received_text)
  @received_text = nil  # Show Text command to skip once the switches before it are set (received_text?)
  @writer = nil         # [map, event] whose Control Variables command runs (written_by)
  @puzzle_open = nil    # map of a Larvitar puzzle whose rocks are still shown (clear_larvitar_rocks)
  @announced = {}       # location id => true: the check already showed the player their own item

  def self.log(text)
    File.open(LOG_FILE, "ab") { |f| f.write("[#{Time.now.strftime('%H:%M:%S')}] #{text}\n") }
  rescue StandardError
  end

  # Called every frame on the overworld.
  def self.update
    leave_past($game_map.map_id) # on foot, through a map connection
    pump
    send_map if @socket
    send_story if @socket
    resync if @resync_needed
    give_pending_items
    open_story_gates
    ciel_gate
    railnet_trip
    railnet_notice
    meet_cain
    call_elias
    lift_story_masks
    clear_larvitar_rocks
  rescue StandardError => e
    log("update error: #{e.class}: #{e.message}\n#{e.backtrace.first(5).join("\n")}")
  end

  # --- connection ---

  def self.pump
    try_connect if !@socket && Time.now.to_f >= @next_connect
    poll if @socket
  end

  def self.try_connect
    @next_connect = Time.now.to_f + RETRY_SECONDS
    @socket = Socket.tcp(HOST, PORT, connect_timeout: 0.05)
    @buffer = String.new
    @sent_map = nil
    @sent_story = nil
    log("connected to the client")
    send_msg("cmd" => "hello", "version" => PROTOCOL_VERSION)
  rescue StandardError
    @socket = nil
  end

  def self.disconnect
    log("disconnected from the client") if @socket
    @socket.close rescue nil
    @socket = nil
    @ap_ready = false
  end

  def self.send_msg(msg)
    return false unless @socket

    @socket.write(JSON.generate(msg) + "\n")
    true
  rescue StandardError
    disconnect
    false
  end

  def self.poll
    loop do
      chunk = @socket.read_nonblock(65536, @read_buffer, exception: false)
      break if chunk == :wait_readable
      return disconnect if chunk.nil?

      @buffer << chunk
    end
    while (newline = @buffer.index("\n"))
      line = @buffer.slice!(0..newline).force_encoding(Encoding::UTF_8)
      handle_line(line)
    end
  rescue IOError, SystemCallError
    disconnect
  end

  def self.handle_line(line)
    handle(JSON.parse(line))
  rescue StandardError => e
    log("message not handled: #{e.class}: #{e.message}: #{line[0, 200]}\n#{e.backtrace.first(5).join("\n")}")
  end

  # The client writes it in the AP data storage, read by the PopTracker pack
  def self.send_map
    map_id = $game_map&.map_id
    return if !map_id || map_id == @sent_map

    @sent_map = map_id if send_msg("cmd" => "map", "id" => map_id)
  end

  # The client writes them in the AP data storage, read by the PopTracker pack
  def self.send_story
    return unless @story && $game_switches && $game_variables

    values = {}
    @story["switches"].each { |id| values["S#{id}"] = $game_switches[id] == true }
    @story["variables"].each { |id| values["V#{id}"] = $game_variables[id].is_a?(Integer) ? $game_variables[id] : 0 }
    return if values == @sent_story

    @sent_story = values if send_msg("cmd" => "story", "values" => values)
  end

  def self.handle(msg)
    case msg["cmd"]
    when "init"
      @locations = {}
      @pending_items.clear # the client sends all the items again after "init"
      @story = msg["story"]
      @sent_story = nil
      msg["locations"].each { |loc| loc["keys"].each { |key| @locations[key] = loc } }
      $PokemonGlobal.ap_location_keys = @locations.keys.to_h { |key| [key, true] }
      options = msg["options"] || {}
      $PokemonGlobal.ap_story_gates = options["story_gates"] || "leader"
      @passwords = options["passwords"] || {}
      @ap_ready = true
      apply_passwords(false) if $game_map && $game_map.map_id != AME[0]
      @resync_needed = true
      log("init: #{msg['locations'].length} locations, seed #{msg['seed']}, slot #{msg['slot']}, " \
          "story_gates #{$PokemonGlobal.ap_story_gates}")
      seed = msg["seed"].to_s
      if $PokemonGlobal.ap_seed && $PokemonGlobal.ap_seed != seed && ($PokemonGlobal.ap_item_index || 0) > 0
        log("save of seed #{$PokemonGlobal.ap_seed}: the items of seed #{seed} are given from the first")
        $PokemonGlobal.ap_item_index = 0
      end
      $PokemonGlobal.ap_seed = seed
    when "items"
      msg["items"].each { |item| @pending_items[item["index"]] = item }
    when "ap_status"
      @ap_ready = msg["connected"]
      log("AP server #{@ap_ready ? 'connected' : 'disconnected'}")
    end
  end

  # --- passwords ---

  def self.apply_passwords(game_start)
    on = []
    @passwords.each do |name, value|
      next if name == "exppercent" || (START_PASSWORDS.include?(name) && !game_start)

      id = PASSWORD_HASH[name]
      next log("unknown password #{name}") unless id

      $game_switches[id] = value == true
      on << name if value == true
    end
    if @passwords.key?("exppercent")
      percent = @passwords["exppercent"]
      $game_switches[:Percent_Exp_Gains] = !percent.nil?
      $game_variables[:Exp_Percent] = percent if percent
      on << "exppercent #{percent}" if percent
    end
    $game_map.need_refresh = true
    log("passwords#{game_start ? ' (game start)' : ''}: #{on.empty? ? 'none' : on.join(', ')}")
  end

  # [map, event] the interpreter runs (or ran last: it keeps them once the event ended)
  def self.event_of(interpreter) = [interpreter.map_id, interpreter.event_id]

  def self.key_of(map_id, event_id, page, index) = "#{map_id}:#{event_id}:#{page}:#{index}"

  def self.ame_question?(interpreter, command)
    event_of(interpreter) == AME && command.indent == 0 && command.parameters[0] == ["Yes", "No"]
  end

  def self.wait_for_passwords
    return if @ap_ready && @passwords

    log("Ame waits for the client")
    window = Kernel.pbCreateMessageWindow
    # \wtnp[0]: shown at once without waiting for a key
    Kernel.pbMessageDisplay(window, _INTL("Waiting for Archipelago...\\wtnp[0]"), false, tts: false)
    until @ap_ready && @passwords
      Graphics.update
      Input.update
      window.update
      pump
    end
  ensure
    Kernel.pbDisposeMessageWindow(window) if window
  end

  # --- locations ---

  # Where the event script about to run is: [map, event, page, first command, last command, list], or nil.
  def self.script_position(interpreter)
    list = interpreter.list
    index = interpreter.index
    map_id, event_id = event_of(interpreter)
    return nil if !list || !index || !event_id || event_id <= 0 || map_id != $game_map.map_id

    event = $game_map.events[event_id]
    return nil unless event

    # the running list, not the current page: the page may change while the event runs
    page = event.event.pages.index { |pg| pg.list.equal?(list) }
    return nil unless page

    first = index
    first -= 1 while first > 0 && list[first].code == 655 # command_355 has moved @index to the last script line
    [map_id, event_id, page, first, index, list]
  end

  def self.ap_key?(key)
    return @locations.key?(key) if @ap_ready

    keys = $PokemonGlobal&.ap_location_keys
    keys.is_a?(Hash) && keys.key?(key)
  end

  # AP location key of the give of `item` by the running script, or nil (vanilla give).
  def self.give_key(item)
    pos = @scripts.last
    return nil if !pos || @vanilla > 0

    map_id, event_id, page, first, last, list = pos
    keys = (first..last).map { |i| [key_of(map_id, event_id, page, i), i] }.select { |key, _| ap_key?(key) }
    return nil if keys.empty?

    found = keys.find { |_, i| list[i].parameters.join(" ").include?(":#{item}") }
    repeat_key((found || keys.first)[0])
  end

  # Repeated give (REPEAT_MARK): the first key not collected yet, nil once all are
  def self.repeat_key(key)
    return key unless ap_key?("#{key}#{REPEAT_MARK}2")

    n = 1
    current = key
    while collected?(current)
      n += 1
      current = "#{key}#{REPEAT_MARK}#{n}"
      return nil unless ap_key?(current)
    end
    current
  end

  def self.badge_key(script)
    pos = @scripts.last
    return nil if !pos || !script.match?(BADGE_SCRIPT)

    key = key_of(*pos[0, 4])
    ap_key?(key) ? key : nil
  end

  def self.run_script(interpreter, script)
    pos = script_position(interpreter)
    @scripts.push(pos)
    @collected = false
    text = script.to_s
    n = pos && leader_at(*pos[0, 3])
    key = !n && badge_key(text)
    owned = pos && text.match(OWNED_SCRIPT)
    owned_key = owned && own_give_key(pos, owned[1])
    crystal = text.match(CRYSTAL_SCRIPT)
    result = if owned_key
               collected?(owned_key)
             elsif crystal
               crystal_level >= crystal[1].to_i
             elsif n
               leader_script(n, text) { yield }
             elsif key
               collect(key)
             else
               yield
             end
    skip_received_text(interpreter) if @collected
    step_aside(pos) if pos && pos[0, 2] == HYDE[:event] && text.strip == HYDE[:end_script]
    result
  ensure
    @scripts.pop
  end

  # Hyde faces right: the player stands on his row, or below him
  def self.step_aside(pos)
    map_id, event_id, = pos
    event = $game_map.events[event_id]
    return if !event || !$game_self_switches[[map_id, event_id, "A"]]

    tx, ty = HYDE[:spot]
    route = if $game_player.x == event.x && $game_player.y == event.y + 1
              [PBMoveRoute::Right, PBMoveRoute::Down]
            else
              [PBMoveRoute::Down] + [event.x > tx ? PBMoveRoute::Left : PBMoveRoute::Right] * (event.x - tx).abs
            end
    Kernel.pbMessage(_INTL(HYDE[:text]))
    pbMoveRoute(event, route)
    pbWait(1) while event.move_route_forcing
    log("Hyde steps aside to #{[event.x, event.y].inspect} (spot #{[tx, ty].inspect})")
  end

  def self.event_placed(event, map_id)
    return if [map_id, event.event.id] != HYDE[:event] || !$game_self_switches ||
              !$game_self_switches[[map_id, event.event.id, "A"]]

    event.moveto(*HYDE[:spot])
  end

  def self.skip_text?(map_id, event_id, text)
    rx = CHECK_TEXTS[[map_id, event_id]]
    return false if !rx || @check_event != [map_id, event_id] || !text.to_s.match?(rx)

    log("text skipped after a check: #{text.to_s[0, 40]}")
    true
  end

  def self.skip_choice?(map_id, event_id, choices)
    CHECK_TEXTS.key?([map_id, event_id]) && @check_event == [map_id, event_id] && choices == ["Yes", "No"]
  end

  # An event that gives an item only when the bag has none (Membership Card: "IF SCRIPT
  # $PokemonBag.pbQuantity(:MEMBERSHIPCARD)>0", give in the ELSE branch): key of the AP give of `item` in the same page
  def self.own_give_key(pos, item)
    map_id, event_id, page, = pos
    event = $game_map.events[event_id]
    return nil unless event

    event.event.pages[page].list.each_with_index do |cmd, i|
      next unless [111, 355, 655].include?(cmd.code) && cmd.parameters.join(" ").include?(":#{item})")

      key = key_of(map_id, event_id, page, i)
      return key if ap_key?(key) && i != pos[3]
    end
    nil
  end

  def self.collected?(key)
    checked = $PokemonGlobal&.ap_checked || []
    loc = @ap_ready ? @locations[key] : nil
    return checked.include?(key) unless loc

    checked.include?(loc["id"]) || (loc["keys"] & checked).any?
  end

  # A give in a script command ($PokemonBag.pbStoreItem, the badge line) is announced by the next commands: Play SE,
  # then "\PN received 5 Poké Balls!". Adrienn, Hardy and Saphira's chests set the leader's switch before the text
  def self.skip_received_text(interpreter)
    list = interpreter.list
    index = interpreter.index
    return unless list && index && [355, 655].include?(list[index].code) # not an IF SCRIPT (command_111)

    i = index + 1
    i += 1 if list[i]&.code == 250 # Play SE
    switch = i
    i += 1 while list[i]&.code == 121 # Control Switches
    return unless list[i] && list[i].code == 101 && list[i].parameters[0].to_s.match?(RECEIVED_TEXT)

    if i > switch
      @received_text = list[i]
      interpreter.instance_variable_set(:@index, switch - 1) # the interpreter runs the switches, then received_text?
      return
    end

    i += 1
    i += 1 while list[i] && list[i].code == 401 # continuation lines of the text
    interpreter.instance_variable_set(:@index, i - 1) # the interpreter moves on to the next command
    log("vanilla text skipped: #{list[index + 1..i - 1].map(&:code).inspect}")
  end

  # Whether this Show Text command is the one skip_received_text left after the switches
  def self.received_text?(command)
    return false unless @received_text && @received_text.equal?(command)

    @received_text = nil
    log("vanilla text skipped after a switch: #{command.parameters[0]}")
    true
  end

  def self.give(item, &vanilla_give)
    key = give_key(item)
    return vanilla(&vanilla_give) unless key

    application = item.to_s.match?(APPLICATION)
    return true if application && collected?(key)

    collect(key)
    $game_map.need_refresh = true if application # APPLICATION_STACKS
    true
  end

  def self.vanilla
    @vanilla += 1
    yield
  ensure
    @vanilla -= 1
  end

  # true: the event goes on as if the item was received
  def self.collect(key)
    @collected = true
    pos = @scripts.last
    @check_event = pos[0, 2] if pos
    $PokemonGlobal.ap_checked ||= []
    loc = @ap_ready ? @locations[key] : nil
    unless loc
      $PokemonGlobal.ap_checked |= [key]
      log("check #{key} recorded while the client is not connected")
      Kernel.pbMessage(_INTL("\\se[itemlevel]Found an Archipelago item!\\nIt will be sent when the Pokemon Reborn " \
                             "Client is connected."))
      return true
    end
    $PokemonGlobal.ap_checked |= [loc["id"]]
    send_msg("cmd" => "check", "locations" => [loc["id"]])
    log("check #{loc['id']} (#{key}): #{loc['item']} for #{loc['player']}")
    verb = BALL_KINDS.include?(loc["kind"]) ? "found" : "obtained"
    if loc["own"]
      @announced[loc["id"]] = true
      Kernel.pbMessage("\\se[itemlevel]#{$Trainer.name} #{verb} \\c[1]#{plain(loc['item'])}\\c[0]!")
    else
      Kernel.pbMessage("\\se[itemlevel]#{$Trainer.name} #{verb} \\c[1]#{plain(loc['item'])}\\c[0] for " \
                       "\\c[1]#{plain(loc['player'])}\\c[0]!")
    end
    true
  end

  # A name from the multiworld in a message: not read as message codes or tags
  PLAIN = { "\\" => "\\\\", "&" => "&amp;", "<" => "&lt;", ">" => "&gt;" }.freeze
  def self.plain(text) = text.to_s.gsub(/[\\&<>]/, PLAIN)

  # Item balls taken before the save was ever connected: self switch A on
  def self.resync
    @resync_needed = false
    $PokemonGlobal.ap_checked = ($PokemonGlobal.ap_checked || []).map do |entry|
      entry.is_a?(String) && @locations[entry] ? @locations[entry]["id"] : entry
    end.uniq
    ids = $PokemonGlobal.ap_checked.grep(Integer)
    @locations.each do |key, loc|
      next unless BALL_KINDS.include?(loc["kind"])

      map_id, event_id = key.split(":").map(&:to_i)
      ids << loc["id"] if $game_self_switches[[map_id, event_id, "A"]]
    end
    ids.uniq!
    return if ids.empty?

    send_msg("cmd" => "check", "locations" => ids)
    log("resync: #{ids.length} locations")
  end

  # --- story gates (story_gates badge / both) ---

  def self.badge_gates? = $PokemonGlobal&.ap_story_gates == "badge"

  def self.held_gates? = HELD_GATES.include?($PokemonGlobal&.ap_story_gates)

  def self.gym_stories = ($PokemonGlobal.ap_gym_story ||= {})

  def self.fights_won = ($PokemonGlobal.ap_fights_won ||= [])

  # Only while the leader's own event runs: S586 Pulse App is also set in the Grand Hall
  def self.withhold?(kind, id, value)
    return false unless held_gates? && $Trainer && LEADER_AFTER.include?([kind, id, value]) && pbMapInterpreterRunning?

    interp = pbMapInterpreter
    pos = script_position(interp)
    n = leader_at(*event_of(interp), pos && pos[2])
    return false if !n || !LEADERS[n].after.include?([kind, id, value])

    if win_scene?(n)
      @win_scene[:set] |= [[kind, id]]
      $game_map.need_refresh = true
    end
    return false if $Trainer.badges[n]

    $PokemonGlobal.ap_withheld = withheld_leaders | [n]
    $game_map.need_refresh = true
    log("#{kind} #{id} = #{value} held back until the #{BADGE_NAMES[n]}")
    true
  end

  def self.withheld_leaders = ($PokemonGlobal.ap_withheld ||= [])

  # Badge index of the leader whose page this is (page nil: unknown), or nil
  def self.leader_at(map_id, event_id, page)
    n = LEADER_EVENTS[[map_id, event_id]]
    return n if !n || !LEADERS[n].shared || page.nil?

    LEADERS[n].fight.include?(page) || LEADERS[n].win == page ? n : nil
  end

  def self.waiting_for_badge?(n)
    n && $PokemonGlobal && withheld_leaders.include?(n) && !$Trainer.badges[n]
  end

  def self.unconditional_page(pages, index)
    @unconditional_pages ||= {}
    @unconditional_pages[pages[index].object_id] ||= deep_copy(pages[index]).tap do |page|
      c = page.condition
      c.switch1_valid = c.switch2_valid = c.variable_valid = c.self_switch_valid = false
    end
  end

  # Pages an event picks from instead of its own ([]: the event is not there, nil: its own)
  def self.leader_pages(map_id, event)
    return [] if [map_id, event.id] == AVALUGG && real_switch(AVALUGG_CLEAR)
    return [] if celebi_hidden?(map_id, event)
    return [] if larvitar_rock?(map_id, event) || fallen_item_taken?(map_id, event.id)
    return silent_pages(map_id, event) if application_taken?(map_id, event.id)

    pages = event.pages
    n = LEADER_EVENTS[[map_id, event.id]]
    return nil if win_view_of(n)
    arena = arena_pages(map_id, event.id, pages)
    return arena if arena
    return [unconditional_page(pages, LEADERS[n].win)] if waiting_for_badge?(n)
    return nil if n == ADRIENN # gym_view picks the fight page; no fight during the errand, whose gifts end with it
    return kept_pages(LEADERS[n], pages) if keep_fight_page?(n)
    return pages[0, 1] if keep_fight_page?(LEADER_TRIGGERS[[map_id, event.id]])

    door_pages(LEADER_DOORS[[map_id, event.id]], pages)
  end

  # Rock of a solved Larvitar puzzle: the game leaves those the Larvitar did not eat, for good, in front of the items
  def self.larvitar_rock?(map_id, event)
    solved = LARVITAR_PUZZLES[map_id]
    solved && event.name == "Yum" && real_switch(solved) && @puzzle_open != map_id
  end

  # A puzzle solved under the player's eyes: its rocks go away in a fade, once the Larvitar's exit scene is over
  def self.clear_larvitar_rocks
    map_id = $game_map.map_id
    solved = LARVITAR_PUZZLES[map_id]
    if solved && !real_switch(solved)
      @puzzle_open = map_id
    elsif @puzzle_open != map_id
      @puzzle_open = nil
    elsif can_give_items?
      fade_larvitar_rocks(map_id)
    end
  end

  # Self switch A: a rock the Larvitar ate
  def self.fade_larvitar_rocks(map_id)
    left = $game_map.events.any? { |id, e| e.event.name == "Yum" && !$game_self_switches[[map_id, id, "A"]] }
    return @puzzle_open = nil unless left

    refresh_in_fade { @puzzle_open = nil }
    log("map #{map_id}: puzzle solved, rocks removed")
  end

  # The block runs once the screen is dark. The sprites are updated there: they show the new pages when it comes back
  def self.refresh_in_fade
    pbFadeOutIn(99999) do
      yield
      $game_map.refresh
      $scene.spriteset.update if $scene.respond_to?(:spriteset)
    end
  end

  def self.fallen_item_taken?(map_id, event_id)
    taken = FALLEN_FROM[[map_id, event_id]]
    taken && $game_self_switches[taken]
  end

  def self.application_taken?(map_id, event_id)
    key = APPLICATION_STACKS[[map_id, event_id]]
    key && $PokemonGlobal && ap_key?(key) && collected?(key)
  end

  # Same pages (look, conditions) without their commands: the event stays there and does not answer
  def self.silent_pages(map_id, event)
    @silent_pages ||= {}
    @silent_pages[[map_id, event.id]] ||= deep_copy(event.pages).each do |page|
      page.list = [RPG::EventCommand.new(0, 0, [])]
    end
  end

  # the event picks the last page whose conditions hold
  def self.kept_pages(leader, pages)
    fight = leader.fight.map { |i| pages[i] }
    return fight unless leader.shared

    pages.reject.with_index { |_, i| leader.fight.include?(i) } + fight
  end

  def self.door_pages(n, pages)
    return nil unless n

    _, _, open, locked = LEADERS[n].door
    return [unconditional_page(pages, locked)] if waiting_for_badge?(n)

    keep_fight_page?(n) ? [unconditional_page(pages, open)] : nil
  end

  # Whether the badge opens leader n's story now, nil if not: :held (a win held back by withhold?) or :point (the story
  # reached the leader's point without the fight)
  def self.story_due(n)
    leader = LEADERS[n]
    return nil if !held_gates? || !$Trainer || !$Trainer.badges[n] || $game_switches[leader.switch]
    return :held if withheld_leaders.include?(n)

    :point if badge_gates? && !fight_won?(n) && leader.point.call
  end

  # Shade's story: railnet_trip
  def self.open_story_gates
    return unless held_gates? && can_give_items?

    LEADERS.each_key do |n|
      due = ![RAILNET_LEADER, SAPHIRA].include?(n) && story_due(n)
      open_story(n, due) if due
    end
  end

  # due: story_due(n)
  def self.open_story(n, due)
    leader = LEADERS[n]
    held = due == :held
    $PokemonGlobal.ap_withheld = withheld_leaders - [n]
    gym_stories[n] = $game_variables[leader.story_var[1]] if leader.gym && !held
    if n == SAMSON && $game_map.map_id == FIORE_MANSION
      refresh_in_fade { set_story(leader.after) }
    else
      set_story(leader.after)
    end
    log(held ? "story of leader #{n} released by the #{BADGE_NAMES[n]}" :
               "story gate of leader #{n} opened by the #{BADGE_NAMES[n]}, the fight stays available")
  end

  # Ace's scene without the Suspension Badge: the city waits for it
  def self.hold_city?(id, value)
    return false unless id == CITY_RESTORE && value && held_gates? && $Trainer && !$Trainer.badges[CIEL]
    return false unless pbMapInterpreterRunning? && event_of(pbMapInterpreter) == ACE_SCENE

    $PokemonGlobal.ap_withheld = withheld_leaders | [CIEL]
    log("City Restore held back until the #{BADGE_NAMES[CIEL]}")
    true
  end

  # V332 Get ya Kecle on: 0 not started, 1 (set by ACE_SCENE) to 10 (done)
  def self.keep_kecleon_quest?(id)
    return false unless id == KECLEON_QUEST && real_var(id).to_i > 0

    pbMapInterpreterRunning? && event_of(pbMapInterpreter) == ACE_SCENE
  end

  # Ciel beaten: Ace's scene restores the city, S733 being off
  def self.ciel_gate
    return unless held_gates? && $Trainer && $Trainer.badges[CIEL] && can_give_items?
    return if $game_switches[CITY_RESTORE] || $PokemonGlobal.ap_past

    held = withheld_leaders.include?(CIEL)
    return unless held || (badge_gates? && $game_switches[FIORE_FISSURE] && !$game_switches[CIEL_SWITCH])

    $PokemonGlobal.ap_withheld = withheld_leaders - [CIEL]
    RESTORED_FLY.each { |map_id| $PokemonGlobal.visitedMaps[map_id] = true }
    $game_variables[KECLEON_QUEST] = 1 if $game_variables[KECLEON_QUEST] == 0
    # a player standing in the old city is in the past until they leave it
    travel(past_map?($game_map.map_id) ? :city : nil)
    log("city restored by the #{BADGE_NAMES[CIEL]}")
    Kernel.pbMessage(_INTL(RESTORE_NOTICE))
  end

  def self.variable_set(id, value)
    return if id != TAKA

    if value.to_i >= TAKA_STAYS
      $game_switches[TAKA_WAITS] = false
    elsif value == TAKA_COMES && !$game_switches[TAKA_ROUTE]
      log("Taka comes along: S#{TAKA_ROUTE}")
      set_story([[:switch, TAKA_ROUTE, true]])
    end
  end

  # Whether the player has the follower added under that name (pbAddDependency2)
  def self.following?(name) = ($PokemonGlobal.dependentEvents || []).any? { |e| e && e[8] == name }

  # Before a transfer to WITS_END with Taka still along: he stays at the Scrapyard, with the values set in the game by
  # Europa's scene and his train
  def self.leave_taka(map_id)
    return unless $PokemonGlobal && WITS_END.include?(map_id)
    return unless $game_switches[TAKA_FOLLOWS] || following?(TAKA_NAME)

    pbRemoveDependency2(TAKA_NAME)
    pbDeregisterPartner
    set_story([[:switch, TAKA_FOLLOWS, false], [:switch, TAKA_WAITS, false]])
    if $game_variables[TAKA].to_i.between?(TAKA_COMES, TAKA_ASLEEP)
      set_story([[:var, TAKA, TAKA_ASLEEP], [:switch, EUROPA_AWAY, false]])
    end
    log("Taka stays at the Scrapyard (V#{TAKA} = #{$game_variables[TAKA]})")
  end

  def self.items_left?(items) = items.any? { |map_id, id| !$game_self_switches[[map_id, id, "A"]] }

  # Before a transfer: the trains leading to the items still there are back at their start
  def self.reset_yard_trains(map_id)
    from = $game_map&.map_id
    values = []
    if map_id == YARD
      values << [:var, PIT_TRAIN, 0] if from == PIT_SIDE && items_left?(PIT_ITEMS)
      values << [:var, HILL_TRAIN, 0] if items_left?(HILL_ITEMS)
      if $game_variables[TOP_TRAIN].to_i > 1 && $game_variables[TOP_PUSHED].to_i > 0 && items_left?(TOP_ITEMS)
        values << [:var, TOP_TRAIN, 1]
      end
    elsif map_id == YARD_TOP && from == YARD && items_left?(TOP_ITEMS)
      values.concat(TOP_RIDES.map { |id| [:var, id, 0] })
    end
    values.reject! { |_, id, value| $game_variables[id].to_i == value }
    return if values.empty?

    set_story(values)
    log("Scrapyard trains: #{values.map { |_, id, value| "V#{id} = #{value}" }.join(', ')}")
  end

  # The player's own moves in the scene (209 Set Move Route, -1 the player), written for an arrival by 663 ev173:
  # skipped where the way is blocked
  def self.free_europa_scene(map)
    map.events[EUROPA_SCENE[1]].pages[0].list.each do |command|
      command.parameters[1].skippable = true if command.code == 209 && command.parameters[0] == -1
    end
  end

  # [[:switch / :var, id, value]...]
  def self.set_story(values)
    values.each do |kind, id, value|
      if kind == :var
        $game_variables[id] = value
      else
        $game_switches[id] = value
      end
    end
    $game_map.need_refresh = true
  end

  def self.railnet_trip
    due = story_due(RAILNET_LEADER)
    return unless due && can_give_items?
    return if $game_map.map_id == RAILNET_SCENE[0]
    return if $PokemonGlobal.surfing || $PokemonGlobal.diving || $PokemonGlobal.lavasurfing

    $PokemonGlobal.ap_railnet_return = [$game_map.map_id, $game_player.x, $game_player.y, $game_player.direction]
    open_story(RAILNET_LEADER, due)
    log("Railnet cutscene, back to #{$PokemonGlobal.ap_railnet_return.inspect} after it")
    transfer_player(RAILNET_SCENE[0], *RAILNET_SPOT, 8)
  end

  # As Fly does; the block runs once the screen is dark
  def self.transfer_player(map_id, x, y, direction)
    pbFadeOutIn(99999) do
      yield if block_given?
      $game_temp.player_new_map_id = map_id
      $game_temp.player_new_x = x
      $game_temp.player_new_y = y
      $game_temp.player_new_direction = direction
      $scene.transfer_player
      $game_map.autoplay
      $game_map.refresh
    end
  end

  # The Transfer Player parameters to use instead, nil: the event's own
  def self.railnet_return(map_id, event_id, parameters)
    back = $PokemonGlobal&.ap_railnet_return
    return nil if !back || [map_id, event_id] != RAILNET_SCENE || parameters[0, 2] != [0, RAILNET_SHADE[0]]

    [0, *back, parameters[5]]
  end

  def self.railnet_returned
    set_story(RAILNET_SHADE[1])
    $PokemonGlobal.ap_railnet_return = nil
    $PokemonGlobal.ap_railnet_notice = true
    log("Railnet cutscene: back where the player was")
  end

  def self.railnet_notice
    return unless $PokemonGlobal&.ap_railnet_notice && can_give_items?

    $PokemonGlobal.ap_railnet_notice = false
    Kernel.pbMessage(RAILNET_NOTICE)
  end

  def self.meet_cain
    return if $game_map.map_id != CAIN_ENTRANCE[0] || $game_variables[CAIN_STORY] != 3
    return unless CAIN_ENTRANCE[1].include?($game_player.x) && $game_player.y == CAIN_ENTRANCE[2]
    return unless can_give_items?

    set_story([[:var, CAIN_STORY, 4]])
    log("Cain called at the entrance of Jasper Ward (E6 Story 4)")
  end

  def self.call_elias
    return unless held_gates?
    return if $game_map.map_id != ELIAS_SALON[0] || $game_player.y.to_i < ELIAS_SALON[1]
    return if $game_switches[ELIAS_SWITCH] || !$game_switches[LEADERS[RADOMUS].switch] || !LEADERS[RADOMUS].point.call
    return unless can_give_items?

    set_story([[:switch, ELIAS_SWITCH, true]])
    log("Elias called in the castle salon (S#{ELIAS_SWITCH})")
  end

  def self.fight_won?(n) = fights_won.include?(n)

  # A leader's fight page: fight, badge line, then the gift IF whose success sets the story
  def self.leader_script(n, script)
    if script.match?(BADGE_SCRIPT)
      start_win_scene(n)
      gym_stories[n] ||= gym_story(n) if gym_steps?(n)
      $PokemonGlobal.ap_fights_won = fights_won | [n]
      $game_map.need_refresh = true
      # Fight played after the story moved on. Adrienn and Hardy set their switch between the badge line and the gift.
      # Amaria's success also sets V381, which the gate leaves alone
      @late_fight = $game_switches[LEADERS[n].switch] && !gym_steps?(n) && n != AMARIA
      key = badge_key(script)
      return key ? collect(key) : yield
    end
    return yield unless script.include?("pbReceiveItem")

    result = yield
    @late_fight ? false : result
  end

  # --- WIN_SCENES: the gym's events (gym_of) read each `after` value once the leader's event has set it (withhold?),
  # held back or not, and until then the value from before the fight.
  # @win_scene: { leader:, story: the story_var before, set: [[kind, id]...] } ---

  def self.start_win_scene(n)
    return unless WIN_SCENES.include?(n) && held_gates?

    @win_scene = { leader: n, story: gym_steps?(n) ? gym_story(n) : real_var(LEADERS[n].story_var[1]), set: [] }
  end

  def self.win_scene?(n)
    return false if !@win_scene || @win_scene[:leader] != n || !pbMapInterpreterRunning?

    event_of(pbMapInterpreter) == LEADERS[n].event
  end

  # n when its gym's events read the values of the win scene, nil if not
  def self.win_view_of(n)
    n if WIN_SCENES.include?(n) && $PokemonGlobal && (win_scene?(n) || waiting_for_badge?(n))
  end

  def self.win_value(n, kind, id)
    value = LEADERS[n].after_value(kind, id)
    return value if value.nil? || !win_scene?(n) || @win_scene[:set].include?([kind, id])

    kind == :switch ? !value : @win_scene[:story]
  end

  def self.keep_fight_page?(n)
    return false if !n || n == SAPHIRA || !badge_gates?

    real_switch(LEADERS[n].switch) && !fight_won?(n)
  end

  # While the event picks its page or tests a condition, the switches and variables read through gym_value
  def self.gym_view(map_id, event_id)
    outer = [@gym_view, @fight_view, @story_view, @titania_view, @win_view]
    n = gym_of(map_id, event_id)
    @win_view = win_view_of(n)
    left = GYM_LEAVE[[map_id, event_id]]
    @gym_view = gym_active?(n) && !left&.call ? n : nil
    f = FIGHT_VIEW[[map_id, event_id]]
    @fight_view = keep_fight_page?(f) ? f : nil
    @story_view = story_masks_at(map_id, event_id)
    @titania_view = TITANIA_EVENTS.include?([map_id, event_id])
    yield
  ensure
    @gym_view, @fight_view, @story_view, @titania_view, @win_view = outer
  end

  def self.masks_done = ($PokemonGlobal.ap_masks_done ||= [])

  # V193 E14 Story from the end of Ametrine City (439 ev157: 30) to Terra beaten (Champion Room 456 ev3: 44)
  def self.glitch_window? = real_var(193).between?(30, 44)

  # story_gates badge: the Gravity Badge stands for Terra's fight
  def self.terra_badge? = badge_gates? && $Trainer && $Trainer.badges[TERRA] == true

  # Samson's scene after Ametrine City (357 ev21 page 0, V193 E14 Story 30, sets 31) not seen yet
  def self.ametrine_scene_due? = real_var(193) == 30

  # Ciel's Battle Pass 3 (357 ev15 page 7, V276 E15 Story 34-36)
  def self.ciel_pass_due? = glitch_window? && terra_badge? && real_var(276).between?(34, 36) && !ametrine_scene_due?

  # From Samson's win (E12 Story 13 read by 357 ev16 outside his gym's steps: page 2, his scene) until the backstage is
  # left after the scene (STORY_MASKS samson lifted)
  def self.terra_scene?
    e12 = real_var(173)
    return !gym_active?(SAMSON) if e12 == 13

    e12 >= 14 && story_mask_on?(:samson)
  end

  # Whether 357 ev15 shows Samson: pages 2-5, 7, 8 (page 0 is Terra, 1, 6 and 9 have no sprite)
  def self.samson_spot?
    return false if terra_scene?
    return real_var(193) >= 31 || ciel_pass_due? if glitch_window?

    e15 = real_var(276)
    return e15 < 40 if e15 >= 34

    e15 < 2 && real_var(193) >= 45
  end

  # Samson stands on 357 ev15, or on 357 ev21 (page 0 on E14 Story 30, his scene after Ametrine City)
  def self.samson_away?
    return false if @samson_call

    samson_spot? || (glitch_window? && real_var(193) == 30 && !terra_scene?)
  end

  # The commands of Samson's challenge (SAMSON_CHALLENGE) once the player's talk with him on SAMSON_SPOT ends, nil: none.
  # His event's page is the one it shows without samson_pause
  def self.samson_challenge(interpreter)
    map_id, spot, talks = SAMSON_SPOT
    return nil if event_of(interpreter) != [map_id, spot] || $game_map.map_id != map_id
    return nil if $game_temp.player_transferring || fight_won?(SAMSON)

    page = $game_map.events[spot]&.event&.pages&.index { |pg| pg.list.equal?(interpreter.list) }
    samson = $game_map.events[SAMSON_CHALLENGE[1]]
    return nil if !talks.include?(page) || !samson

    @samson_call = true
    samson.refresh
    list = samson.list
    SAMSON_CHALLENGE[2].any? { |i| samson.event.pages[i].list.equal?(list) } ? list : nil
  ensure
    if @samson_call
      @samson_call = false
      samson.refresh
    end
  end

  # The challenge goes on from the talk (Interpreter#command_end): one dialogue, see samson_follow_line
  def self.samson_follow = @samson_follow = true

  # The first box of the challenge going on from the talk, without SAMSON_NAME (nil: as it is)
  def self.samson_follow_line(interpreter, line)
    return nil if !@samson_follow || event_of(interpreter) != SAMSON_CHALLENGE[0, 2]

    @samson_follow = false
    line.to_s.start_with?(SAMSON_NAME) ? line.to_s.delete_prefix(SAMSON_NAME) : nil
  end

  # The challenge ends: the talk's event, kept locked (facing the player) while the challenge went on from it, unlocked
  def self.samson_challenge_end(interpreter)
    return if event_of(interpreter) != SAMSON_CHALLENGE[0, 2] || $game_map.map_id != SAMSON_CHALLENGE[0]

    @samson_follow = false
    $game_map.events[SAMSON_SPOT[1]]&.unlock
  end

  def self.titania_story = $PokemonGlobal&.ap_titania_story || 0

  # The value a variable write sets: TITANIA_EVENTS write the E13 Story to Titania's own value
  def self.titania_write(id, value)
    return value if id != E13_STORY || !pbMapInterpreterRunning? || !TITANIA_EVENTS.include?(event_of(pbMapInterpreter))

    $PokemonGlobal.ap_titania_story = value
    log("Titania's E13 Story: #{value} (the story stays at #{[value, real_var(id)].max})")
    [value, real_var(id)].max
  end

  # the values outside gym_view
  def self.real_var(id) = $game_variables.__ap_get_variable(id)

  def self.real_switch(id) = $game_switches.__ap_get_switch(id)

  # Whether STORY_MASKS[key] still applies; latched once done and left
  def self.story_mask_on?(key)
    mask = STORY_MASKS[key]
    return true unless mask[:done]
    return !mask[:done].call unless mask[:left]
    return false if masks_done.include?(key)
    return true if !mask[:done].call || $game_map.map_id == mask[:left]

    $PokemonGlobal.ap_masks_done = masks_done | [key]
    $game_map.need_refresh = true
    log("story mask #{key} lifted")
    false
  end

  # story_masks_at only looks at the current map's masks: latches the :left ones from any map
  def self.lift_story_masks
    return unless $PokemonGlobal && $game_map

    STORY_MASKS.each { |key, mask| story_mask_on?(key) if mask[:left] }
  end

  # [[:switch / :var, id, value]...] the event reads instead of the story, nil: none
  def self.story_masks_at(map_id, event_id)
    return nil unless $PokemonGlobal

    keys = [*STORY_MASK_EVENTS[map_id], *STORY_MASK_EVENTS[[map_id, event_id]]]
    return nil if keys.empty?

    values = keys.select { |key| story_mask_on?(key) }.flat_map { |key| STORY_MASKS[key][:values] }
    values.empty? ? nil : values
  end

  def self.story_value(kind, id) = @story_view&.find { |k, i, _| k == kind && i == id }&.last

  def self.gym_steps?(n)
    return false if !n || !LEADERS[n].gym || !badge_gates?
    return gym_stories.key?(n) && gym_story(n) < ARENA_DONE if n == SAPHIRA # only once skip_tournament split them
    return false unless real_switch(LEADERS[n].switch)
    return true if n == ADRIENN && !fight_won?(n) # the errand counts past the value set after the fight

    gym_story(n) < LEADERS[n].story_var[2]
  end

  def self.gym_active?(n)
    return false unless gym_steps?(n)
    return true unless fight_won?(n) && !samson_win_running?(n)

    gym_stories.key?(n) && gym_story(n) >= LEADERS[n].gym[2]
  end

  # Samson's fight page (356 ev43) after its badge line, until it sets E12 Story 13 (gym_write?): the Ringmaster
  # (356 ev42) and Samson keep their page 0 in the arena (page 1 on 13 has no sprite)
  def self.samson_win_running?(n)
    return false if n != SAMSON || !pbMapInterpreterRunning? || $game_map.map_id != LEADERS[n].event[0]

    event_of(pbMapInterpreter) == LEADERS[n].event
  end

  def self.gym_of(map_id, event_id) = GYM_EVENTS[map_id] || GYM_EVENTS[[map_id, event_id]]

  # the value a switch / variable reads during gym_view (nil: its own)
  def self.gym_value(kind, id)
    story = story_value(kind, id)
    return story unless story.nil?
    return titania_story if @titania_view && kind == :var && id == E13_STORY
    return false if @fight_view && kind == :switch && id == LEADERS[@fight_view].switch

    won = @win_view && win_value(@win_view, kind, id)
    return won unless won.nil?
    return nil unless @gym_view
    return (kind == :var ? 0 : false) if (LEADERS[@gym_view].gym[3] || []).include?([kind, id])

    value = LEADERS[@gym_view].after_value(kind, id)
    return nil if value.nil?
    return gym_story(SAPHIRA) >= SAPHIRA_CHEST if kind == :switch && @gym_view == SAPHIRA

    kind == :switch ? !value : gym_story(@gym_view)
  end

  # --- Labradorra Arena, the only way on foot to Victory Road ---

  def self.arena_story = gym_steps?(SAPHIRA) ? gym_story(SAPHIRA) : real_var(E19_STORY)

  # Pages of the arena's doors instead of their own (nil: their own, []: not there)
  def self.arena_pages(map_id, event_id, pages)
    spot = [map_id, event_id]
    if ARENA_DOORS.include?(spot)
      return [arena_menu(pages, arena_story > 31 ? 1 : 0)] if arena_choice?

      [unconditional_page(pages, 1)] if arena_story >= ARENA_DONE && arena_open?
    elsif ARENA_FRONT.include?(spot)
      [unconditional_page(pages, 1)] if arena_story >= ARENA_DONE
    elsif ARENA_EXIT.include?(spot)
      [unconditional_page(pages, 0)] if arena_story >= ARENA_DONE
    elsif ARENA_BACK.include?(spot)
      [] if held_gates? && !$Trainer.badges[SAPHIRA]
    end
  end

  # The siege is over and the tournament is not, with the Treasure Badge
  def self.arena_choice?
    badge_gates? && $Trainer.badges[SAPHIRA] && arena_story.between?(LEADERS[SAPHIRA].gym[1], ARENA_DONE - 1)
  end

  def self.arena_open?
    !$PokemonGlobal.visitedMaps[VICTORY_ROAD] || ARENA_ITEMS.any? { |id| !real_switch(id) }
  end

  # The door's own commands (weather off, transfer to the lobby) under the first choice, the same with a transfer to the
  # arena's back exit under the second
  def self.arena_menu(pages, index)
    @arena_menus ||= {}
    @arena_menus[pages[index].object_id] ||= deep_copy(unconditional_page(pages, index)).tap do |page|
      enter = page.list.reject { |c| c.code == 0 }.each { |c| c.indent += 1 }
      leave = deep_copy(enter)
      transfer = leave.index { |c| c.code == 201 }
      leave[transfer].parameters = [0, VICTORY_ROAD, 23, 54, 0, 1]
      leave.insert(transfer, RPG::EventCommand.new(355, 1, ["RebornAP.skip_tournament"]))
      page.list = [RPG::EventCommand.new(101, 0, [ARENA_TEXT]), RPG::EventCommand.new(102, 0, [ARENA_CHOICES.dup, 3]),
                   *[enter, leave, []].each_with_index.flat_map do |commands, i|
                     [RPG::EventCommand.new(402, 0, [i, ARENA_CHOICES[i]]), *commands, RPG::EventCommand.new(0, 1, [])]
                   end,
                   RPG::EventCommand.new(404, 0, []), RPG::EventCommand.new(0, 0, [])]
    end
  end

  # Straight to Victory Road: the story goes to the end of the tournament, the arena keeps its own value
  def self.skip_tournament
    story = real_var(E19_STORY)
    if story < ARENA_DONE
      set_story(LEADERS[SAPHIRA].after)
      gym_stories[SAPHIRA] = story
      log("tournament skipped with the #{BADGE_NAMES[SAPHIRA]}: the arena stays at E19 Story #{story}")
    end
    reset_victory_road
  end

  # What the back exit does on its first crossing, which would otherwise come after the player's progress there
  def self.reset_victory_road
    map_id, event_id = VICTORY_ROAD_EXIT
    return if $game_self_switches[[map_id, event_id, "A"]]

    $cache.map_load(map_id).events[event_id].pages[0].list.each do |command|
      from, to, value = command.parameters
      (from..to).each { |id| $game_switches[id] = value == 0 } if command.code == 121
      (from..to).each { |id| $game_variables[id] = 0 } if command.code == 122
    end
    $game_self_switches[[map_id, event_id, "A"]] = true
  end

  def self.gym_story(n) = gym_stories[n] || LEADERS[n].gym[1]

  def self.castle_lit?(map_id, event_id, tone)
    return false if !CASTLE_MAPS.include?(map_id) || [map_id, event_id] == LEADERS[RADOMUS].event || !$PokemonGlobal
    return false unless [tone.red, tone.green, tone.blue, tone.gray].map(&:round) == CASTLE_DARK

    e11 = real_var(159)
    return true if e11 >= CASTLE_REOPENED

    e11 == 0 && badge_gates? && !fight_won?(RADOMUS)
  end

  # The box said instead of the one starting with `line`, nil: the event's own
  def self.gym_text(map_id, event_id, line)
    n, texts = GYM_TEXTS[[map_id, event_id]]
    return nil if !n || !gym_active?(n)

    texts[line.to_s.rstrip]
  end

  def self.badge_notice(n)
    leader = LEADERS[n]
    return if !leader || !leader.notice || !badge_gates?
    return if $game_switches[leader.switch] || fight_won?(n) || !leader.point.call

    Kernel.pbMessage(leader.notice)
  end

  # A Control Variables command run by `interpreter`: a parallel event has its own, while the map's may be idle (Terra's
  # words to Florinia after Saphira, 778 ev27, E19 Story 108)
  def self.written_by(interpreter)
    outer = @writer
    @writer = event_of(interpreter)
    yield
  ensure
    @writer = outer
  end

  def self.gym_write?(id, value)
    writer = @writer || (event_of(pbMapInterpreter) if pbMapInterpreterRunning?)
    return false unless writer

    n = gym_of(*writer)
    return false if !gym_steps?(n) || LEADERS[n].story_var[1] != id

    gym_stories[n] = value
    $game_map.need_refresh = true
    log("gym of leader #{n}: story #{value} (the story stays at #{$game_variables[id]})")
    true
  end

  def self.event_setup(interpreter)
    @check_event = nil
    @received_text = nil
    @win_scene = nil
    backstage_actors_home(interpreter)
  end

  # BACKSTAGE_SCENES: the actors back on their spot and page, as when the map loads
  def self.backstage_actors_home(interpreter)
    page = BACKSTAGE_SCENES[event_of(interpreter)]
    return if !page || $game_map.map_id != interpreter.map_id
    return unless $game_map.events[interpreter.event_id]&.event&.pages&.[](page)&.list.equal?(interpreter.list)

    BACKSTAGE_ACTORS.each do |id|
      actor = $game_map.events[id]
      next unless actor

      actor.moveto(actor.event.x, actor.event.y)
      actor.instance_variable_set(:@page, nil) # refresh sets the page up again: sprite, through
      actor.refresh
    end
  end

  # AMETRINE_SCENE ends: its last command (hiding AMETRINE_CIEL) runs at the next map update
  def self.ametrine_scene_end(interpreter)
    return if event_of(interpreter) != AMETRINE_SCENE || $game_map.map_id != AMETRINE_SCENE[0] || real_var(276) < 2

    page = BACKSTAGE_SCENES[AMETRINE_SCENE]
    return unless $game_map.events[AMETRINE_SCENE[1]]&.event&.pages&.[](page)&.list.equal?(interpreter.list)

    pbFadeOutIn(99999) do
      ciel = $game_map.events[AMETRINE_CIEL]
      ciel.character_name = "" if ciel
      $game_map.refresh
    end
  end

  # Changes the data of a map, once per map (Cache_Game#map_load). `load`: map id => map data
  def self.map_loaded(map_id, map, &load)
    copy_events(map_id, map, &load) if COPIED_EVENTS.key?(map_id)
    restore_gift(map_id, map, &load) if RESTORED_GIFTS.key?(map_id)
    popplio_gift(map) if map_id == POPPLIO[:map]
    free_europa_scene(map) if map_id == EUROPA_SCENE[0]
    add_magician(map_id, map) if map_id == MAGICIAN[:map]
    add_celebi(map_id, map) if [CELEBI[:present], CELEBI[:past]].include?(map_id)
  end

  # --- copied events (COPIED_EVENTS) ---

  def self.copy_events(map_id, map)
    source_map, copies = COPIED_EVENTS[map_id]
    source = yield(source_map).events
    copies.each do |from, (id, x, y)|
      event = deep_copy(source[from])
      event.id = id
      event.x, event.y = x, y if x
      event.pages.reject! { |page| page.condition.switch1_valid && page.condition.switch1_id == LOWER_LEVEL }
      map.events[id] = event
    end
    log("map #{map_id}: events #{copies.keys.join(', ')} of map #{source_map} copied")
  end

  # --- gifts cut from the restored city (RESTORED_GIFTS) ---

  # Both pages end with the same "Control Variables" (code 122). The commands only the old one has before it go in at
  # the same index, so the give keeps its command number (MOD_EVENTS of tools/export_apworld.py)
  def self.restore_gift(map_id, map)
    source_map, event_id, page = RESTORED_GIFTS[map_id]
    list = map.events[event_id].pages[page].list
    old = yield(source_map).events[event_id].pages[page].list
    from, to = [list, old].map { |commands| commands.index { |command| command.code == 122 } }
    list.insert(from, *deep_copy(old[from...to]))
    log("map #{map_id}: gift of #{source_map}:#{event_id} back in event #{event_id}")
  end

  # --- Coral Lighthouse, Popplio accepted (POPPLIO) ---

  # The give takes the place of the empty command (code 0) that ends the "Yes" branch: no command number changes.
  # The engine joins it to the script above (pbAddPokemon)
  def self.popplio_gift(map)
    list = map.events[POPPLIO[:event]].pages[POPPLIO[:page]].list
    script = list[POPPLIO[:refused]].parameters[1]
    list[POPPLIO[:accepted]] = RPG::EventCommand.new(355, list[POPPLIO[:accepted]].indent, [script])
    log("map #{POPPLIO[:map]}: Popplio's gift also given when accepted")
  end

  # --- Agate Circus magician (MAGICIAN) ---

  def self.add_magician(map_id, map)
    MAGICIAN_MOVED.each do |spot|
      event = map.events[spot[:event]]
      event.x, event.y = spot[:x], spot[:y]
      event.pages.each { |page| page.graphic.direction = spot[:direction] } if spot[:direction]
    end
    ids = [[MAGICIAN, "RebornAP.magician"], [MAGICIAN_POKEMON, "RebornAP.magician_pokemon"]].map do |spec, script|
      add_event(map, spec, script).tap { |event| event.pages << magician_gone_page }.id
    end
    log("magician added to map #{map_id} (events #{ids.join(', ')})")
  end

  def self.magician_gone_page
    RPG::Event::Page.new.tap do |gone|
      gone.condition.variable_valid = true
      gone.condition.variable_id, gone.condition.variable_value = MAGICIAN[:gone]
    end
  end

  # An event of one page that runs `script` when talked to
  def self.add_event(map, spec, script)
    event = RPG::Event.new(spec[:x], spec[:y])
    event.id = map.events.keys.max + 1
    event.name = spec[:name]
    shown = event.pages[0]
    shown.graphic.character_name = spec[:sprite]
    shown.graphic.direction = spec[:direction]
    shown.step_anime = spec.fetch(:step_anime, false)
    shown.list = [RPG::EventCommand.new(355, 0, [script]), RPG::EventCommand.new]
    map.events[event.id] = event
  end

  def self.magician_pokemon
    pbSEPlay(MAGICIAN_POKEMON[:cry])
    Kernel.pbMessage(_INTL(MAGICIAN_TEXTS[:pokemon]))
  end

  def self.magician
    texts = MAGICIAN_TEXTS
    return Kernel.pbMessage(_INTL(texts[:tauros])) if $game_switches[:Riding_Tauros]

    ask = texts[:ask_again]
    unless $PokemonGlobal.ap_magician_met
      texts[:intro].each { |text| Kernel.pbMessage(_INTL(text)) }
      $PokemonGlobal.ap_magician_met = true
      ask = texts[:ask_first]
    end
    spot = Kernel.pbConfirmMessage(_INTL(ask)) && fly_destination
    return Kernel.pbMessage(_INTL(texts[:cancel])) unless spot

    pbCommonEvent(CENTER_CLEAR)
    return Kernel.pbMessage(_INTL(texts[:partner])) if $game_player.pbHasDependentEvents?

    Kernel.pbMessage(_INTL(texts[:go]))
    pbSEPlay(MAGICIAN[:sound])
    log("magician: to #{spot.inspect}")
    transfer_player(*spot, 2) do
      Kernel.pbCancelVehicles
      $game_player.direction_fix = false
      $game_variables[:Forced_Field_Effect] = 0
    end
    pbEraseEscapePoint
  end

  # [map, x, y], nil if cancelled
  def self.fly_destination
    return Blindstep.flyMenu if $game_switches[:Blindstep]

    spot = nil
    pbFadeOutIn(99999) do
      spot = PokemonRegionMap.new(PokemonRegionMapScene.new(pbGetCurrentRegion, false)).pbStartFlyScreen
    end
    spot
  end

  # [map, x, y] of a town map Fly point (empty: no point)
  def self.fly_spot(spot)
    return spot if spot.empty? || $game_switches[CITY_RESTORE]

    PRE_RESTORE_FLY.fetch(spot[0], spot)
  end

  # --- Celebi and the Reborn City of the past (CELEBI) ---

  def self.add_celebi(map_id, map)
    log("Celebi added to map #{map_id} (event #{add_event(map, CELEBI, 'RebornAP.celebi').id})")
  end

  # The old Opal Ward has him only once the player travelled
  def self.celebi_hidden?(map_id, event)
    map_id == CELEBI[:past] && event.name == CELEBI[:name] && !$PokemonGlobal&.ap_past
  end

  def self.celebi
    texts = CELEBI_TEXTS
    past = $PokemonGlobal.ap_past
    pbSEPlay(CELEBI[:cry])
    lines = past ? [texts[:waiting]] : [texts[:again]]
    lines = texts[:first] if !past && !$PokemonGlobal.ap_celebi_met
    lines.each { |text| Kernel.pbMessage(_INTL(text)) }
    $PokemonGlobal.ap_celebi_met = true
    trip = choose_trip unless past
    return unless past ? Kernel.pbConfirmMessage(_INTL(texts[:ask_present])) : trip

    transfer_player(trip == :city ? CELEBI[:past] : CELEBI[:present], *CELEBI[:landing]) { travel(trip) }
    pbEraseEscapePoint
  end

  # nil: the player stays
  def self.choose_trip
    texts = CELEBI_TEXTS
    if PROJECTS.none? { |id| $game_switches[id] }
      return Kernel.pbConfirmMessage(_INTL(texts[:ask_past])) ? :city : nil
    end

    choices = { **texts[:trips], nil => texts[:stay] }.transform_values { |text| _INTL(text) }
    Kernel.pbChoice(_INTL(texts[:ask_trip]), choices)
  end

  # trip: :city, :projects or nil (the present). The switches are the whole difference: events, doors and Fly points
  # read S479 City Restore and the PROJECTS
  def self.travel(trip)
    $PokemonGlobal.ap_past = trip
    set_story([[:switch, CITY_RESTORE, trip != :city]])
    show_projects
    $PokemonGlobal.ap_projects = nil unless trip
    log(trip ? "to the past: #{trip}" : "back to the present")
  end

  # The PROJECTS paid in the present: off during the :projects trip, except in the GRAND_HALL, where one can still be
  # paid
  def self.show_projects(map_id = nil)
    paid = ($PokemonGlobal.ap_projects || []) | PROJECTS.select { |id| $game_switches[id] }
    $PokemonGlobal.ap_projects = paid
    shown = $PokemonGlobal.ap_past != :projects || GRAND_HALL.include?(map_id)
    changed = paid.reject { |id| $game_switches[id] == shown }
    set_story(changed.map { |id| [:switch, id, shown] }) if changed.any?
  end

  # Called before a transfer (the new map's events must read the right switches) and on each frame
  def self.leave_past(map_id)
    trip = $PokemonGlobal&.ap_past
    return unless trip
    return travel(nil) unless past_map?(map_id, trip)

    show_projects(map_id) if trip == :projects
  end

  def self.past_map?(map_id, trip = :city)
    @past_maps ||= {}
    @past_maps.fetch([map_id, trip]) do |key|
      trees = map_trees(map_id)
      inside, outside = PAST_TREES[trip]
      @past_maps[key] = PAST_MAPS.include?(map_id) || ((trees & inside).any? && (trees & outside).empty?)
    end
  end

  # the map and its parents
  def self.map_trees(map_id)
    trees = []
    while map_id && map_id != 0 && !trees.include?(map_id)
      trees << map_id
      map_id = $cache.mapinfos[map_id]&.parent_id
    end
    trees
  end

  # --- items ---

  def self.map_loading
    previous = @map_loading
    @map_loading = true
    yield
  ensure
    @map_loading = previous
  end

  def self.can_give_items?
    !(@map_loading || pbMapInterpreterRunning? || $game_temp.message_window_showing || $game_temp.menu_calling ||
      $game_player.moving? || $game_switches[:In_Battle])
  end

  def self.give_pending_items
    return if @pending_items.empty? || !can_give_items?

    index = $PokemonGlobal.ap_item_index || 0
    @pending_items.delete_if { |i, _| i < index }
    while (item = @pending_items.delete(index))
      give_item(item)
      index += 1
      $PokemonGlobal.ap_item_index = index
    end
  end

  def self.give_item(item)
    return give_badge($1.to_i, item) if item["symbol"].to_s =~ /\ABADGE(\d+)\z/

    symbol = item["symbol"]&.to_sym
    return give_crystal(item) if symbol == CRYSTAL_KEY
    return log("unknown item #{item.inspect}") unless symbol && $cache.items[symbol]

    qty = [item["qty"].to_i, 1].max
    stored = $PokemonBag.pbStoreItem(symbol, qty)
    log("item #{item['index']}: #{symbol} x#{qty} from #{item['from']} (stored: #{stored})")
    label = item["name"]
    if !stored
      Kernel.pbMessage("Received \\c[1]#{plain(label)}\\c[0] from #{plain(item['from'])}, but you already have 999...")
    else
      announce(item, label)
      ask_exp_all if symbol == EXP_ALL[0]
    end
  end

  def self.announce(item, label, article = "")
    return if @announced.delete(item["own_location"])

    Kernel.pbMessage("\\se[itemlevel]Received #{article}\\c[1]#{plain(label)}\\c[0] from \\c[1]#{plain(item['from'])}\\c[0]!")
  end

  def self.ask_exp_all
    off, on, switch = EXP_ALL
    return unless Kernel.pbConfirmMessage(_INTL("Would you like to turn the EXP All on now?"))

    $game_switches[switch] = true
    $PokemonBag.pbChangeItem(off, on)
    log("Exp. All turned on")
  end

  # highest crystal in the bag (0: none)
  def self.crystal_level
    (CRYSTALS.rindex { |c| $PokemonBag.pbHasItem?(c) } || -1) + 1
  end

  # The game's events take the crystal they replace (Iolia Valley map 335 ev157 / 158, map 343 ev3)
  def self.keep_crystal?(item)
    return false unless CRYSTALS.include?(item)

    log("#{item} not taken: the Crystal Key gives the crystals")
    true
  end

  def self.give_crystal(item)
    level = crystal_level
    return log("item #{item['index']}: Crystal Key from #{item['from']}, all crystals owned") if level >= CRYSTALS.length

    $PokemonBag.__ap_pbDeleteItem(CRYSTALS[level - 1]) if level > 0
    stored = $PokemonBag.__ap_pbStoreItem(CRYSTALS[level], 1)
    log("item #{item['index']}: #{CRYSTALS[level]} from #{item['from']} (stored: #{stored})")
    announce(item, item["name"])
  end

  def self.give_badge(n, item)
    $Trainer.badges[n] = true
    log("item #{item['index']}: badge #{n} from #{item['from']}")
    announce(item, item["name"], "the ")
    badge_notice(n)
    open_story_gates
    $game_map.need_refresh = true if n == SAPHIRA # arena_pages
  end
end

# Hooks. Each alias wraps whatever the method is at load time (the randomizer's versions included).
class Interpreter
  attr_reader :map_id, :event_id, :list, :index

  alias_method :__ap_pbExecuteScript, :pbExecuteScript unless method_defined?(:__ap_pbExecuteScript)

  def pbExecuteScript(script)
    RebornAP.run_script(self, script) { __ap_pbExecuteScript(script) }
  end

  alias_method :__ap_command_102, :command_102 unless method_defined?(:__ap_command_102)

  # Show Choices
  def command_102
    if RebornAP.skip_choice?(@map_id, @event_id, @list[@index].parameters[0])
      @branch[@list[@index].indent] = 1
      return true
    end
    return __ap_command_102 unless RebornAP.ame_question?(self, @list[@index])

    RebornAP.wait_for_passwords
    RebornAP.apply_passwords(true)
    @branch[@list[@index].indent] = 1
    true
  end

  alias_method :__ap_setup, :setup unless method_defined?(:__ap_setup)
  alias_method :__ap_command_201, :command_201 unless method_defined?(:__ap_command_201)

  # only the map's interpreter: parallel events and common events start their own while the event runs
  def setup(list, event_id, map_id = nil)
    __ap_setup(list, event_id, map_id)
    RebornAP.event_setup(self) if equal?(pbMapInterpreter)
  end

  # Transfer Player. The engine started the transfer once @index moved on (a message still showing makes it run this
  # command again). @event_id 0: on a map connected to 196 the engine would unlock its event 26
  def command_201
    back = RebornAP.railnet_return(@map_id, @event_id, @parameters)
    return __ap_command_201 unless back

    index = @index
    params = @parameters
    @parameters = back
    result = __ap_command_201
    if @index != index
      RebornAP.railnet_returned
      @event_id = 0
    end
    result
  ensure
    @parameters = params if params
  end

  alias_method :__ap_command_223, :command_223 unless method_defined?(:__ap_command_223)

  # Change Screen Color Tone
  def command_223
    return __ap_command_223 unless RebornAP.castle_lit?(@map_id, @event_id, @parameters[0])

    $game_screen.start_tone_change(Tone.new(0, 0, 0, 0), @parameters[1] * 2)
    true
  end

  alias_method :__ap_command_101, :command_101 unless method_defined?(:__ap_command_101)
  alias_method :__ap_command_111, :command_111 unless method_defined?(:__ap_command_111)

  # Show Text. Reborn's command_101 shows the box itself and joins its continuation lines (401)
  def command_101
    # the interpreter skips the continuation lines
    return true if RebornAP.skip_text?(@map_id, @event_id, @list[@index].parameters[0]) ||
                   RebornAP.received_text?(@list[@index])

    text = RebornAP.gym_text(@map_id, @event_id, @list[@index].parameters[0])
    line = !text && RebornAP.samson_follow_line(self, @list[@index].parameters[0]) # this line only
    return __ap_command_101 unless text || line

    list = @list
    @list = list.dup
    @list[@index] = list[@index].dup.tap { |c| c.parameters = [text || line] }
    i = @index + 1
    while text && list[i] && list[i].code == 401
      @list[i] = list[i].dup.tap { |c| c.parameters = [""] }
      i += 1
    end
    __ap_command_101
  ensure
    @list = list if list
  end

  # Conditional Branch on a switch / variable (not on a script: a leader's fight would run in gym_view)
  def command_111
    return __ap_command_111 unless [0, 1].include?(@parameters[0])

    RebornAP.gym_view(@map_id, @event_id) { __ap_command_111 }
  end

  alias_method :__ap_command_122, :command_122 unless method_defined?(:__ap_command_122)

  # Control Variables: += reads the gym's own story (volunteers of Adrienn's errand, Tower Corybantia 699)
  def command_122
    return __ap_command_122 unless RebornAP.gym_active?(RebornAP.gym_of(@map_id, @event_id))

    RebornAP.gym_view(@map_id, @event_id) { RebornAP.written_by(self) { __ap_command_122 } }
  end

  alias_method :__ap_command_end, :command_end unless method_defined?(:__ap_command_end)

  # End Event. RebornAP.samson_challenge: the interpreter goes on with its commands, as their event; the talk's event
  # stays locked until they end
  def command_end
    RebornAP.ametrine_scene_end(self)
    RebornAP.samson_challenge_end(self)
    list = RebornAP.samson_challenge(self)
    @event_id = RebornAP::SAMSON_CHALLENGE[1] if list
    __ap_command_end
    return unless list

    RebornAP.samson_follow
    @list = list
    @index = -1 # execute_command returns true: update moves on to the first command
    @branch.clear
  end
end

class Game_Switches
  alias_method :__ap_set_switch, :[]= unless method_defined?(:__ap_set_switch)
  alias_method :__ap_get_switch, :[] unless method_defined?(:__ap_get_switch)

  def [](switch_id)
    value = RebornAP.gym_value(:switch, switch_id)
    value.nil? ? __ap_get_switch(switch_id) : value
  end

  def []=(switch_id, value)
    id = switch_id.is_a?(Symbol) ? Switches[switch_id] : switch_id
    return if RebornAP.withhold?(:switch, id, value) || RebornAP.hold_city?(id, value)

    __ap_set_switch(switch_id, value)
  end
end

class Game_Variables
  alias_method :__ap_set_variable, :[]= unless method_defined?(:__ap_set_variable)
  alias_method :__ap_get_variable, :[] unless method_defined?(:__ap_get_variable)

  def [](variable_id)
    value = RebornAP.gym_value(:var, variable_id)
    value.nil? ? __ap_get_variable(variable_id) : value
  end

  def []=(variable_id, value)
    id = variable_id.is_a?(Symbol) ? Variables[variable_id] : variable_id
    return if RebornAP.withhold?(:var, id, value) || RebornAP.gym_write?(id, value) || RebornAP.keep_kecleon_quest?(id)

    __ap_set_variable(variable_id, RebornAP.titania_write(id, value))
    RebornAP.variable_set(id, value)
  end
end

class Game_Event
  alias_method :__ap_refresh, :refresh unless method_defined?(:__ap_refresh)
  alias_method :__ap_initialize, :initialize unless method_defined?(:__ap_initialize)

  # created when the map loads
  def initialize(*args)
    __ap_initialize(*args)
    RebornAP.event_placed(self, @map_id)
  end

  def refresh
    shown = RebornAP.leader_pages(@map_id, @event)
    return RebornAP.gym_view(@map_id, @event.id) { __ap_refresh } unless shown

    pages = @event.pages
    @event.pages = shown
    RebornAP.gym_view(@map_id, @event.id) { __ap_refresh }
  ensure
    @event.pages = pages if pages
  end
end

class Cache_Game
  alias_method :__ap_map_load, :map_load unless method_defined?(:__ap_map_load)

  # The engine keeps each map it loaded, with the changes of map_loaded
  def map_load(mapid)
    map = __ap_map_load(mapid)
    @ap_changed ||= {}
    return map if @ap_changed[mapid]

    @ap_changed[mapid] = true
    RebornAP.map_loaded(mapid, map) { |id| __ap_map_load(id) }
    map
  end
end

class Scene_Map
  alias_method :__ap_transfer_player, :transfer_player unless method_defined?(:__ap_transfer_player)

  # doors, Fly, blackouts...
  def transfer_player(*args)
    RebornAP.leave_past($game_temp.player_new_map_id)
    RebornAP.leave_taka($game_temp.player_new_map_id)
    RebornAP.reset_yard_trains($game_temp.player_new_map_id)
    __ap_transfer_player(*args)
  end

  alias_method :__ap_createSpritesets, :createSpritesets unless method_defined?(:__ap_createSpritesets)

  def createSpritesets
    RebornAP.map_loading { __ap_createSpritesets }
  end
end

class TownMapData
  alias_method :__ap_flyData, :flyData unless method_defined?(:__ap_flyData)

  def flyData
    RebornAP.fly_spot(__ap_flyData)
  end
end

# Add Password in the PC
class PasswordPC
  def shouldShow?
    false
  end
end

class PokemonBag
  alias_method :__ap_pbStoreItem, :pbStoreItem unless method_defined?(:__ap_pbStoreItem)
  alias_method :__ap_pbDeleteItem, :pbDeleteItem unless method_defined?(:__ap_pbDeleteItem)

  def pbStoreItem(item, qty = 1)
    RebornAP.give(item) { __ap_pbStoreItem(item, qty) }
  end

  def pbDeleteItem(item, qty = 1)
    return true if RebornAP.keep_crystal?(item)

    __ap_pbDeleteItem(item, qty)
  end
end

unless Kernel.respond_to?(:__ap_itemBall)
  Kernel.singleton_class.send(:alias_method, :__ap_itemBall, :pbItemBall)
  Kernel.singleton_class.send(:alias_method, :__ap_receiveItem, :pbReceiveItem)
end
def Kernel.pbItemBall(item, quantity = 1, plural = nil)
  RebornAP.give(item) { __ap_itemBall(item, quantity, plural) }
end

def Kernel.pbReceiveItem(item, quantity = 1, plural = nil)
  RebornAP.give(item) { __ap_receiveItem(item, quantity, plural) }
end

Events.onMapUpdate += proc { |sender, e|
  RebornAP.update
}
