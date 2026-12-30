--[[
	Chinese localisation tables for the ULX4 interface (ulx4.cn).

	Maps category names, command help, parameter hints and permission labels.
	Consumed by ulx4.commands.new(), the Commands page and the Groups page.
]]

ulx4 = ulx4 or {}
local API = ulx4

local CN = {}
API.cn = CN

CN.categories = {
	["Admin"] = "管理",
	["Breach"] = "收容失效",
	["Breach Admin"] = "收容失效管理",
	["Chat"] = "聊天",
	["Custom"] = "自定义",
	["Essentials"] = "基础",
	["Fun"] = "娱乐",
	["Info"] = "信息",
	["Menus"] = "菜单",
	["Other"] = "其他",
	["Premium"] = "会员",
	["Rcon"] = "远程控制",
	["Teleport"] = "传送",
	["Uncategorized"] = "未分类",
	["User Management"] = "用户管理",
	["Utility"] = "工具",
	["Voting"] = "投票",
	["_Uncategorized"] = "未分类",
	["Millet"] = "道具",
	["Apple's Creations"] = "音乐播放",
	["Shaky Poopers"] = "娱乐",
}

CN.commands = {
	-- Breach / gamemode (sh_ulx)
	["ulx restart_game"] = "重开服务器(无效)",
	["ulx restart_game_force"] = "强制重开服",
	["ulx restart_round"] = "重开回合",
	["ulx silent restart_round"] = "静默重开回合",
	["ulx force_spawn"] = "法庭角色刷新",
	["ulx dev_force_spawn"] = "收容失效角色刷新",
	["ulx event_force_spawn"] = "事件角色刷新",
	["ulx mega_force_spawn"] = "自选角色刷新",
	["ulx force_scp"] = "刷新SCP",
	["ulx silent force_scp"] = "静默刷新SCP",
	["ulx request_support"] = "请求刷新支援",
	["ulx forcesupport"] = "强制下一次支援",
	["ulx sforcesupport"] = "强制一次支援",
	["ulx prioritysupport"] = "设支援优先级",
	["ulx giveability"] = "给玩家增添新技能",
	["ulx setability"] = "给玩家替换新技能",
	["ulx unability"] = "清空玩家技能",
	["ulx useability"] = "让玩家使用技能",
	["ulx botability"] = "让Bot使用技能",
	["ulx give_bonemerge"] = "给玩家套用外观",
	["ulx setsurvivorname"] = "设置玩家名字",
	["ulx setpremium"] = "给会员天数",
	["ulx expiredate"] = "查会员天数",
	["ulx expiredate_admin"] = "管理员查会员天数",
	["ulx setpenalty"] = "加惩罚D",
	["ulx removepenalty"] = "清惩罚D",
	["ulx getpenalty"] = "查惩罚D",
	["ulx checkpenalty"] = "查自己惩罚D",
	["ulx getpenaltiid"] = "按ID查惩罚D",
	["ulx givepenaltiid"] = "按ID加惩罚D",
	["ulx setlevel"] = "设等级",
	["ulx givelevel"] = "给等级",
	["ulx setlevelid"] = "按ID设等级",
	["ulx givelevelid"] = "按ID给等级",
	["ulx clearbody"] = "清尸体",
	["ulx forceround"] = "切特殊回合",
	["ulx arena"] = "进出竞技场",
	["ulx funnypic"] = "弹出图片",
	["ulx ignore"] = "屏蔽聊天",
	["ulx playurlsound"] = "全服放URL音乐",
	["ulx stopurlsound"] = "停URL音乐",
	["ulx addround"] = "增加回合数",
	["ulx setround"] = "设置剩余回合",
	["ulx xof_support"] = "特殊支援",
	["ulx breachdeveloper"] = "开发者菜单",
	["ulx rx_enablemenu"] = "开启管理菜单",
	["ulx rx_enablecontextmenu"] = "开启右键菜单",
	["ulx giveprefix"] = "授予称号权限",
	["ulx giveprefixid"] = "按ID授予称号权限",
	["ulx sreportmenu"] = "举报菜单",
	["ulx sreportadminmenu"] = "举报管理菜单",
	["ulx sorce_spawn"] = "收容失效角色生成",
	["ulx cancelcmd"] = "取消定时命令",
	["ulx enter"] = "强制进入载具",
	["ulx exit"] = "强制离开载具",
	["ulx forcerespawn"] = "强制重生",
	["ulx friends"] = "查Steam好友",
	["ulx hide"] = "隐藏命令回显",
	["ulx watch"] = "监视玩家",
	["ulx watchlist"] = "查看监视列表",
	["ulx propmodel"] = "复制道具模型",
	["ulx propremove"] = "移除准星道具",
	["ulx propspawn"] = "生成道具",

	-- Info
	["ulx adminlog"] = "查管理日志",
	["ulx steamsharing"] = "查家庭共享",
	["ulx lastseenuser"] = "查最后在线",
	["ulx globalban"] = "全球封禁",
	["ulx unglobalban"] = "解除全球封禁",
	["ulx getgaginfo"] = "查禁言记录",
	["ulx getmuteinfo"] = "查静音记录",
	["ulx playtime"] = "游戏时长",
	["ulx profile"] = "玩家资料",
	["ulx logs"] = "操作日志",
	["ulx soundlist"] = "音效表",
	["ulx donate"] = "捐赠",
	["ulx discord"] = "Discord",
	["ulx qq"] = "QQ群",
	["ulx faq"] = "常见问题",
	["ulx rules"] = "服务器规则",
	["ulx wiki"] = "百科",
	["ulx steam"] = "Steam组",
	["ulx usermanagementhelp"] = "用户管理帮助",
	["ulx version"] = "查看版本",
	["ulx debuginfo"] = "调试信息",
	["ulx motd"] = "设置MOTD",
	["ulx resettodefaults"] = "恢复默认",
	["ulx help"] = "帮助",

	-- Groups / users
	["ulx adduser"] = "加入权限组",
	["ulx adduserid"] = "按ID加入权限组",
	["ulx removeuser"] = "移出权限组",
	["ulx removeuserid"] = "按ID移出权限组",
	["ulx tempadduser"] = "临时加入权限组",
	["ulx tempadduserid"] = "按ID临时加入",
	["ulx addgroup"] = "新建权限组",
	["ulx removegroup"] = "删权限组",
	["ulx renamegroup"] = "重命名权限组",
	["ulx groupallow"] = "组加权限",
	["ulx groupdeny"] = "组删权限",
	["ulx userallow"] = "玩家加权限",
	["ulx userallowid"] = "按ID加权限",
	["ulx userdeny"] = "玩家删权限",
	["ulx userdenyid"] = "按ID删权限",
	["ulx setgroupcantarget"] = "设组管理范围",
	["ulx administrate"] = "临时授权",
	["ulx unadministrate"] = "收回授权",
	["ulx getrolechange"] = "查转角色记录",
	["ulx giverolechange"] = "给转角色次数",
	["ulx who"] = "查在线",

	-- Bans / gag / mute
	["ulx kick"] = "踢出",
	["ulx ban"] = "封禁",
	["ulx banid"] = "按ID封禁",
	["ulx banip"] = "按IP封禁",
	["ulx unban"] = "解封",
	["ulx unbanip"] = "解IP封",
	["ulx bancheck"] = "查封禁记录",
	["ulx fakeban"] = "假封禁",
	["ulx sban"] = "静默封禁",
	["ulx dban"] = "限时封禁",
	["ulx multiban"] = "批量封禁",
	["ulx ip"] = "查IP",
	["ulx gag"] = "禁言",
	["ulx ungag"] = "解禁言",
	["ulx gagid"] = "按ID禁言",
	["ulx ungagid"] = "按ID解禁言",
	["ulx mute"] = "静音",
	["ulx unmute"] = "解静音",
	["ulx muteid"] = "按ID静音",
	["ulx unmuteid"] = "按ID解静音",
	["ulx pgag"] = "永久禁言",
	["ulx unpgag"] = "解除永久禁言",
	["ulx printpgags"] = "列出永久禁言",
	["ulx votegag"] = "禁言投票",
	["ulx votemute"] = "静音投票",
	["ulx unvotegag"] = "解禁言投票",
	["ulx unvotemute"] = "解静音投票",

	-- Fun / status
	["ulx slap"] = "抽飞",
	["ulx slay"] = "处死",
	["ulx sslay"] = "静默处死",
	["ulx freeze"] = "冻结",
	["ulx unfreeze"] = "解冻",
	["ulx god"] = "无敌",
	["ulx ungod"] = "取消无敌",
	["ulx hp"] = "设血量",
	["ulx setammo"] = "设弹药",
	["ulx armor"] = "设护甲",
	["ulx strip"] = "收缴武器",
	["ulx give"] = "给实体",
	["ulx giveweapon"] = "给武器",
	["ulx sgive"] = "静默给实体",
	["ulx sgiveweapon"] = "静默给武器",
	["ulx ignite"] = "点燃",
	["ulx unignite"] = "灭火",
	["ulx unigniteall"] = "灭全服火",
	["ulx blind"] = "致盲",
	["ulx unblind"] = "解致盲",
	["ulx cloak"] = "隐身",
	["ulx uncloak"] = "解隐身",
	["ulx ragdoll"] = "变布娃娃",
	["ulx unragdoll"] = "恢复",
	["ulx explode"] = "爆炸",
	["ulx gimp"] = "限制玩家",
	["ulx ungimp"] = "解限制",
	["ulx shock"] = "电击",
	["ulx whip"] = "鞭打",
	["ulx launch"] = "弹飞",
	["ulx respawn"] = "复活",
	["ulx spectate"] = "观察",
	["ulx jail"] = "关监狱",
	["ulx unjail"] = "出狱",
	["ulx jailtp"] = "传监狱",
	["ulx noclip"] = "穿墙",
	["ulx color"] = "设颜色",
	["ulx resetcolor"] = "重置颜色",
	["ulx scale"] = "设模型大小",
	["ulx material"] = "设材质",
	["ulx resetmaterial"] = "重置材质",
	["ulx model"] = "设模型",
	["ulx cleardecals"] = "清弹痕",
	["ulx removetrail"] = "去拖尾",
	["ulx trail"] = "添加拖尾",
	["ulx removeragdolls"] = "清布娃娃",
	["ulx resetdata"] = "重置数据",
	["ulx physgunplayer"] = "物理枪牵引玩家",
	["ulx phygunplayer"] = "物理枪牵引玩家",
	["ulx speed"] = "设移动速度",
	["ulx jumppower"] = "设跳跃力",
	["ulx gravity"] = "设重力",
	["ulx frags"] = "设战绩",
	["ulx deaths"] = "设死亡数",
	["ulx giveammo"] = "设弹药量",
	["ulx givepoints"] = "给积分",
	["ulx brag"] = "炫耀积分",
	["ulx viewpoints"] = "查玩家积分",
	["ulx notifications"] = "发送通知",
	["ulx tsaycolor"] = "彩色聊天公告",
	["ulx csaycolor"] = "彩色屏幕公告",
	["ulx sasay"] = "静默管理员聊天",

	-- Teleport
	["ulx teleport"] = "传到目标",
	["ulx goto"] = "到目标身边",
	["ulx bring"] = "拉目标过来",
	["ulx return"] = "回上次位置",
	["ulx send"] = "传玩家到玩家",
	["ulx fbring"] = "强拉目标",
	["ulx fteleport"] = "强传自己",
	["ulx warp"] = "传传送点",
	["ulx setwarp"] = "设传送点",

	-- Chat
	["ulx csay"] = "屏幕公告",
	["ulx tsay"] = "聊天公告",
	["ulx asay"] = "管理员聊天",
	["ulx psay"] = "私聊",
	["ulx thetime"] = "服务器时间",
	["ulx seeasay"] = "看管理员聊天",
	["ulx seesasay"] = "看静默聊天",
	["ulx adminzone"] = "管理区",
	["ulx firstperson"] = "切人称",
	["ulx thirdperson"] = "第三人称",

	-- Voting
	["ulx votemap"] = "换图投票",
	["ulx votemap2"] = "换图投票2",
	["ulx votekick"] = "踢人投票",
	["ulx voteban"] = "封禁投票",
	["ulx vote"] = "投票",
	["ulx stopvote"] = "终止投票",
	["ulx veto"] = "否决投票",

	-- Server
	["ulx map"] = "换图",
	["ulx maprestart"] = "重启地图",
	["ulx resetmap"] = "重置地图",
	["ulx serverinfo"] = "服务器信息",
	["ulx reservedslots"] = "保留位",
	["ulx rslots"] = "保留位开关",
	["ulx rslotsmode"] = "保留位模式",
	["ulx rslotsvisible"] = "保留位可见",
	["ulx spawnbot"] = "生成bot",
	["ulx bot"] = "生成bot",
	["ulx kickbots"] = "踢bot",
	["ulx stopsounds"] = "停音效",
	["ulx playsound"] = "播放音效",
	["ulx timescale"] = "时间流速",
	["ulx resettimescale"] = "恢复流速",

	-- Script / Rcon
	["ulx luarun"] = "服务器Lua",
	["ulx sendlua"] = "发Lua给玩家",
	["ulx ssendlua"] = "静默发Lua",
	["ulx runscript"] = "执行脚本",
	["ulx runscriptcl"] = "客户端脚本",
	["ulx srunscript"] = "静默执行脚本",
	["ulx srunscriptcl"] = "静默客户端脚本",
	["ulx exec"] = "执行配置",
	["ulx cexec"] = "全服执行",
	["ulx rcon"] = "RCON",
	["ulx convar"] = "设服务器变量",
	["ulx sconvar"] = "静默设服务器变量",
	["ulx ent"] = "实体操作",
	["ulx hook"] = "加hook",
	["ulx removehook"] = "删hook",
	["ulx removehookcl"] = "删客户端hook",
	["ulx gethooktable"] = "查hook表",
	["ulx printhooks"] = "打印hook",
	["ulx getcommandtable"] = "查命令表",
	["ulx timedcmd"] = "定时命令",
	["ulx url"] = "打开网址",
	["ulx surl"] = "静默打开网址",
	["ulx notepad"] = "记事本",

	-- Logging
	["ulx logecho"] = "回显操作",
	["ulx hiddenecho"] = "隐藏自己回显",
	["ulx logevents"] = "记录事件",
	["ulx logfile"] = "写日志文件",
	["ulx logdir"] = "日志目录",
	["ulx logchat"] = "记录聊天",
	["ulx logspawns"] = "记录生成",
	["ulx logspawnsecho"] = "回显生成",
	["ulx logjoinleaveecho"] = "回显进出",
	["ulx voteecho"] = "回显投票",
	["ulx giveprem"] = "给会员",
	["ulx seeanonymousechoes"] = "看匿名操作",
}

-- Rich Chinese descriptions for built-in ULX4 commands.
CN.help = {
	["ulx help"] = "列出你有权限使用的命令。",
	["ulx version"] = "显示 ULX4 版本。",
	["ulx who"] = "列出在线玩家及其权限组。",
	["ulx thetime"] = "显示服务器当前时间。",
	["ulx noclip"] = "切换目标玩家的穿墙模式。",
	["ulx map"] = "切换地图（可选游戏模式）。",
	["ulx kick"] = "踢出目标玩家，可附原因。",
	["ulx slap"] = "抽飞目标玩家（可指定伤害）。",
	["ulx slay"] = "处死目标玩家。",
	["ulx freeze"] = "冻结目标玩家。",
	["ulx unfreeze"] = "解除目标玩家冻结。",
	["ulx god"] = "开启目标玩家的无敌模式。",
	["ulx ungod"] = "关闭目标玩家的无敌模式。",
	["ulx ignite"] = "点燃目标玩家。",
	["ulx unignite"] = "熄灭目标玩家。",
	["ulx hp"] = "设置目标玩家的血量。",
	["ulx armor"] = "设置目标玩家的护甲。",
	["ulx strip"] = "收缴目标玩家的武器。",
	["ulx goto"] = "传送到目标玩家身边。",
	["ulx bring"] = "把目标玩家拉到身边。",
	["ulx teleport"] = "把目标玩家传送到目的玩家身边。",
	["ulx asay"] = "向在线管理员发送消息。",
	["ulx psay"] = "向指定玩家发送私聊消息。",
	["ulx csay"] = "在所有人屏幕中央显示公告。",
	["ulx tsay"] = "向所有玩家发送管理员公告。",
	["ulx ban"] = "封禁目标玩家（时长 0 = 永久）。",
	["ulx unban"] = "按 SteamID 解除封禁。",
	["ulx rcon"] = "在服务器控制台执行命令。",
	["ulx luarun"] = "在服务器执行 Lua 字符串；前缀 '=' 打印结果。",
	["ulx exec"] = "执行服务器 cfg 目录中的配置文件。",
	["ulx cexec"] = "在目标玩家控制台执行命令。",
	["ulx ent"] = "在你的准星位置生成实体。",
	["ulx sendlua"] = "向目标玩家发送 Lua 字符串。",
	["ulx ssendlua"] = "静默向目标玩家发送 Lua 字符串。",
	["ulx url"] = "在目标玩家电脑上打开网址。",
	["ulx surl"] = "静默在目标玩家电脑上打开网址。",
	["ulx vote"] = "发起自定义选项的公开投票（例如 支持|反对）。",
	["ulx stopvote"] = "终止当前正在进行的投票。",
	["ulx votemap"] = "发起换图投票。",
	["ulx votemap2"] = "发起单张或多张地图的换图投票。",
	["ulx veto"] = "在换图投票通过后、切图前否决本次换图。",
	["ulx votekick"] = "发起踢出玩家的投票。",
	["ulx voteban"] = "发起封禁玩家的投票。",
}

CN.paramTypes = {
	string = "文本",
	num = "数值",
	bool = "布尔(0/1)",
	player = "玩家",
	players = "玩家们",
}

CN.hints = {
	["target(s)"] = "目标玩家",
	["targets"] = "目标玩家",
	["target"] = "目标玩家",
	["player"] = "玩家",
	["players"] = "玩家们",
	["destination"] = "目的玩家",
	["reason"] = "原因",
	["damage"] = "伤害",
	["health"] = "血量",
	["armor"] = "护甲",
	["number"] = "数值",
	["map"] = "地图",
	["gamemode"] = "游戏模式",
	["map(s)"] = "地图（可多选）",
	["time"] = "时长",
	["time (0 = permanent)"] = "时长（0 = 永久）",
	["in minutes, 0 is Permanent"] = "分钟（0 = 永久）",
	["message"] = "消息",
	["command"] = "命令",
	["file"] = "配置文件",
	["config"] = "配置文件",
	["classname"] = "实体类名",
	["<flag> : <value> |"] = "<属性> : <值> |",
	["lua"] = "Lua 代码",
	["url"] = "网址",
	["title"] = "标题",
	["options (a|b|c)"] = "选项（用 | 分隔）",
	["steamid"] = "SteamID",
	["SteamID64"] = "SteamID64",
	["group"] = "权限组",
	["access"] = "权限",
	["access tag"] = "访问标签",
	["mode"] = "模式",
	["flag"] = "开关",
	["rounds, default 5"] = "回合数（默认 5）",
	["rounds until restart, default 1"] = "距重启回合数（默认 1）",
	["class name"] = "职业名称",
	["SCP name"] = "SCP 名称",
	["Bot"] = "机器人",
	["supportname"] = "支援阵营",
	["roundname"] = "回合类型",
	["type"] = "类型",
	["admin"] = "管理员",
	["victim"] = "受害者",
	["Image url (MUST BE IMGUR)"] = "图片网址（仅限 Imgur）",
	["sound"] = "音频",
	["color"] = "颜色",
	["Color"] = "颜色",
	["material"] = "材质",
	["model"] = "模型",
	["Points"] = "点数",
	["Text"] = "文本",
	["Type"] = "类型",
	["duration"] = "持续秒数",
	["Number GravityAmount"] = "重力数值",
	["Weapon/Entity"] = "武器/实体",
	["target string"] = "目标字符串",
	["rounds"] = "回合数",
	["技能槽：1主技能，2副技能"] = "技能槽（1 主技能 / 2 副技能）",
	["技能"] = "技能",
	["权限类型"] = "权限类型",
	["Start Width"] = "起始宽度",
	["End Width"] = "结束宽度",
	["Length"] = "长度",
	["Number WalkSpeed"] = "步行速度",
	["Number RunSpeed"] = "奔跑速度",
	["Print script to console?"] = "是否打印脚本输出到控制台",
	["Rotation"] = "旋转角度",
	["address"] = "IP 地址",
	["amount"] = "数量",
	["args"] = "参数",
	["identifier"] = "标识符",
	["minutes"] = "分钟",
	["minutes, 0 for perma"] = "分钟（0 = 永久）",
	["multiplier"] = "倍率",
	["name"] = "名称",
	["pathname"] = "脚本路径",
	["power"] = "力度",
	["seconds"] = "秒数",
	["string"] = "字符串",
	["string to run"] = "要执行的字符串",
	["value"] = "数值",
	["variable"] = "变量名",
}

CN.accessCategories = {
	["Command"] = "命令",
	["Cvar"] = "ConVar",
	["Other"] = "其他",
	["XGUI"] = "XGUI 管理",
	["CAMI"] = "CAMI 权限",
	["AWarn"] = "AWarn 警告",
	["GProfiler"] = "GProfiler 性能",
	["sReport"] = "举报系统",
}

CN.accessNames = {
	awarn_warn = "警告玩家",
	awarn_delete = "删除警告",
	awarn_immune = "免疫警告",
	awarn_options = "警告设置",
	awarn_view = "查看警告",
	awarn_remove = "移除警告",
	fprofiler = "函数性能分析",
	gprofiler = "全局性能分析",
	sreport_popup = "举报弹窗",
	sreport_sit = "举报旁观",
	sreport_forcejoinsit = "强制加入旁观",
	sreport_managepos = "管理举报位置",
	sreport_adminmenu = "举报管理菜单",
	sreport_activemenu = "举报活动菜单",
	sreport_createreport = "创建举报",
	["有这个指令代表有了沙盒菜单"] = "沙盒菜单权限",
}

function CN.category(cat)
	if type(cat) ~= "string" then return cat end
	return CN.categories[cat] or cat
end

function CN.commandTitle(name)
	if type(name) ~= "string" then return nil end
	return CN.commands[string.lower(name)]
end

function CN.commandHelp(name, fallback)
	local lower = string.lower(tostring(name or ""))
	local help = CN.help[lower]
	if help then return help end
	local title = CN.commands[lower]
	if title then return title end
	return fallback or ""
end

function CN.hint(hint)
	if type(hint) ~= "string" or hint == "" then return hint end
	return CN.hints[hint] or CN.hints[string.lower(hint)] or hint
end

function CN.paramType(t)
	if type(t) ~= "string" then return t end
	return CN.paramTypes[t] or t
end

function CN.accessCategory(cat)
	if not cat or cat == "" then return "其他" end
	local mapped = CN.accessCategories[cat]
	if mapped then return mapped end
	if type(cat) == "string" then
		local sub = cat:match("^Cmds %- (.+)$")
		if sub then return "Cmds - " .. CN.category(sub) end
		if cat == "_Uncategorized Cmds" then return "Cmds - 未分类" end
	end
	return cat
end

function CN.accessName(access)
	if type(access) ~= "string" then return nil end
	if CN.accessNames[access] then return CN.accessNames[access] end
	return CN.commands[string.lower(access)]
end

function CN.accessDescription(desc, access)
	if type(desc) ~= "string" or desc == "" then
		return access and CN.accessName(access) or ""
	end
	local target = desc:match("^Grants access to the (.+) command$")
	if target then
		local title = CN.accessName(target)
		if title then
			return "允许使用「" .. title .. "」命令（" .. target .. "）"
		end
		return "允许使用 " .. target .. " 命令"
	end
	if desc == "A privilege from CAMI" then
		return "来自 CAMI 的权限"
	end
	return desc
end
