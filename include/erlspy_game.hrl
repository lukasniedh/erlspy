-record(game, {
    players = [],
    roles = #{},        %% #{PlayerId => resistance | spy}
    max_players = 5,
    started = false,

    phase = lobby,      %% lobby | team_proposal | voting | mission | finished
    round = 0,          %% mission number (1..5)
    leader_index = 0,   %% whose turn to pick team

    proposed_team = [], %% [PlayerId]
    votes = #{},        %% #{PlayerId => yes | no}
    rejected_proposals_in_row = 0,
    
    mission_cards = #{}, %% #{PlayerId => success | fail}
    mission_log = [],    %% history of results

    winner = none        %% none | resistance | spies
}).