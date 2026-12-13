#!/bin/zsh
# ctl.sh '<elixir expression>' : evaluate in the running harness over Erlang distribution
. ~/.nvm/nvm.sh >/dev/null 2>&1
elixir --sname ctl$$ --cookie s52 -e '
[expr] = System.argv()
{:ok, h} = :inet.gethostname()
r = :rpc.call(:"orch@#{h}", Code, :eval_string, [expr])
IO.inspect(elem(r, 0), limit: :infinity, pretty: true, printable_limit: :infinity)' -- "$1"
