%%%-------------------------------------------------------------------
%%% Takes events and sends them to clients
%%%-------------------------------------------------------------------
-module(erlspy_notify).

-export([send_events/2]).

send_events(Events, Clients) ->
    lists:foreach(
      fun(Event) ->
          handle_event(Event, Clients)
      end,
      Events
    ).

handle_event({to_all, Text}, Clients) ->
    lists:foreach(
      fun({_Id, Pid}) ->
          Pid ! {chat, system, Text}
      end,
      maps:to_list(Clients)
    );

handle_event({to_players, Players, Text}, Clients) ->
    lists:foreach(
      fun(PlayerId) ->
          case maps:get(PlayerId, Clients, undefined) of
              undefined -> ok;
              Pid       -> Pid ! {chat, system, Text}
          end
      end,
      Players
    ).
