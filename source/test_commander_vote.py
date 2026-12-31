"""The vote for commander bots starts in SiegeX, with the game's own voting files. Argument: the game's ns2/lua folder."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
mod = Path(__file__).resolve().parents[1] / "output/lua"; game = Path(sys.argv[1])
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace")
hook = 'Post("lua/VotingAddCommanderBots.lua", "lua/siegex/CommanderVote.lua")'
assert hook in read(mod / "sg_Filehook.lua"), "hook missing"
voting = read(game / "Voting.lua")
assert 'if not VotingAddCommanderBotsAllowed() then' in voting, "the game asks another function now"
def world(with_fix, server=True):
    lua = LuaRuntime(); lua.execute("""
RegisterVoteType=function() end SetVoteSuccessfulCallback=function(n,d,f) done=f end AddVoteSetupCallback=function() end
GetGamemode=function() return 'siegex' end kTeam1Index,kTeam2Index=1,2 added={} has={}
rules={botTeamController={GetTeamHasCommander=function(_,t) return has[t] end}} GetGamerules=function() return rules end
OnConsoleAddBots=function(_,n,t,k) added[#added+1]=n..':'..t..':'..k end""")
    lua.globals().Server = server or None; lua.globals().Client = (not server) or None
    lua.execute(read(game / "VotingAddCommanderBots.lua"))
    if with_fix: lua.execute(read(mod / "siegex/CommanderVote.lua"))
    return lua
assert world(False).eval("VotingAddCommanderBotsAllowed()") is False, "the game allows it by itself now: the file can go"
lua = world(True); assert lua.eval("VotingAddCommanderBotsAllowed()") is True
lua.execute("done()"); assert list(lua.globals().added.values()) == ["1:1:com", "1:2:com"]
lua.execute("added={} has={[1]=true} done()"); assert list(lua.globals().added.values()) == ["1:2:com"]
assert world(True, False).eval("VotingAddCommanderBotsAllowed") is None
print("commander vote ok")
