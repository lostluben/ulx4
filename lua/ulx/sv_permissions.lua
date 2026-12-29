--[[
	Built-in permission catalogue and starting group grants (server side).

	Lists the command, cvar and UI permission identifiers recognised by the
	addon together with their default minimum group. Gamemode and third-party
	permissions are not listed here.

	RegisterAccess only adds the default group grants when the permission is
	not already present in any loaded group, so an existing groups.txt keeps
	its customisation.
]]

local UCL = ulx.UCL

local function register(group, category, accesses)
	for i = 1, #accesses do
		UCL.RegisterAccess(accesses[i], group, "", category)
	end
end

UCL.SuppressSave = true

-- user
register(UCL.ACCESS_ALL, "Command", {
	"ulx asay", "ulx help", "ulx motd", "ulx psay", "ulx thetime", "ulx usermanagementhelp", "ulx version",
	"ulx votemap", "ulx who"
})

-- operator
register(UCL.ACCESS_OPERATOR, "Other", {
	"ulx seeasay"
})

-- admin
register(UCL.ACCESS_ADMIN, "Command", {
	"ulx armor", "ulx ban", "ulx blind", "ulx bring", "ulx cloak", "ulx csay", "ulx freeze", "ulx gag",
	"ulx gimp", "ulx god", "ulx goto", "ulx hp", "ulx ignite", "ulx jail", "ulx jailtp", "ulx kick",
	"ulx map", "ulx mute", "ulx noclip", "ulx playsound", "ulx ragdoll", "ulx return", "ulx send",
	"ulx slap", "ulx slay", "ulx spectate", "ulx sslay", "ulx strip", "ulx teleport", "ulx tsay",
	"ulx unban", "ulx unblind", "ulx uncloak", "ulx unfreeze", "ulx ungag", "ulx ungimp", "ulx ungod",
	"ulx unignite", "ulx unigniteall", "ulx unjail", "ulx unmute", "ulx unragdoll", "ulx veto", "ulx vote",
	"ulx voteban", "ulx votekick", "ulx votemap2", "ulx whip"
})
register(UCL.ACCESS_ADMIN, "Cvar", {
	"ulx chattime", "ulx kickafternamechanges", "ulx kickafternamechangescooldown",
	"ulx kickafternamechangeswarning", "ulx mechatenabled", "ulx motddisabledmessage", "ulx motdfile",
	"ulx motdurl", "ulx rslots", "ulx rslotsmode", "ulx rslotsvisible", "ulx showmotd",
	"ulx votebanminvotes", "ulx votebansuccessratio", "ulx votekickminvotes", "ulx votekicksuccessratio",
	"ulx votemap2minvotes", "ulx votemap2successratio", "ulx votemapenabled", "ulx votemapmapmode",
	"ulx votemapmintime", "ulx votemapminvotes", "ulx votemapsuccessratio", "ulx votemapvetotime",
	"ulx votemapwaittime", "ulx welcomemessage"
})
register(UCL.ACCESS_ADMIN, "Other", {
	"ulx physgunplayer", "ulx reservedslots", "ulx seeanonymousechoes", "ulx spawnecho"
})

-- superadmin
register(UCL.ACCESS_SUPERADMIN, "Command", {
	"ulx addgroup", "ulx adduser", "ulx adduserid", "ulx banid", "ulx cexec", "ulx ent", "ulx exec",
	"ulx groupallow", "ulx groupdeny", "ulx luarun", "ulx maul", "ulx rcon", "ulx removegroup",
	"ulx removeuser", "ulx removeuserid", "ulx renamegroup", "ulx setgroupcantarget", "ulx stopvote",
	"ulx userallow", "ulx userallowid", "ulx userdeny", "ulx userdenyid"
})
register(UCL.ACCESS_SUPERADMIN, "Cvar", {
	"ulx logchat", "ulx logdir", "ulx logecho", "ulx logechocolorconsole", "ulx logechocolordefault",
	"ulx logechocoloreveryone", "ulx logechocolormisc", "ulx logechocolorplayer",
	"ulx logechocolorplayerasgroup", "ulx logechocolors", "ulx logechocolorself", "ulx logevents",
	"ulx logfile", "ulx logjoinleaveecho", "ulx logspawns", "ulx logspawnsecho", "ulx voteecho"
})
register(UCL.ACCESS_SUPERADMIN, "Other", {
	"ulx hiddenecho"
})
register(UCL.ACCESS_SUPERADMIN, "XGUI", {
	"xgui_gmsettings", "xgui_managebans", "xgui_managemutes", "xgui_managegroups", "xgui_svsettings"
})

UCL.SuppressSave = false

if UCL.SaveGroups then
	UCL.SaveGroups()
end
