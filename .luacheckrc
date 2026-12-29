std = "lua51"
max_line_length = false
self = false
exclude_files = { "baselines", "dist", ".local" }
globals = {
    "MansaberTools", "MansaberToolsDB", "SlashCmdList", "SLASH_MANSABER1",
    "BINDING_HEADER_MANSABERTOOLS", "BINDING_NAME_MANSABERTOOLS_MANAGEMENT",
    "BINDING_NAME_MANSABERTOOLS_LFG",
    "MansaberTools_Press", "MansaberTools_Management", "MansaberTools_LFG",
    "MansaberTools_OnAddonCompartmentClick", "MansaberTools_OnAddonCompartmentEnter",
    "MansaberTools_OnAddonCompartmentLeave",
}
read_globals = {
    "Minimap", "GetMinimapShape", "GetNumAddOns", "GetAddOnInfo",
    "C_Container", "C_Item", "GetItemInfo", "GetItemInfoInstant", "GetMoney",
    "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown",
    "C_SpellBook", "BOOKTYPE_SPELL", "GetNumSpellTabs", "GetSpellTabInfo",
    "GetSpellBookItemInfo", "GetSpellBookItemName", "GetSpellBookItemTexture",
    "GetSpellSubtext", "GetSpellTexture", "IsPassiveSpell",
    "NUM_BAG_SLOTS", "KEYRING_CONTAINER", "ITEM_QUALITY_COLORS",
    "SetItemButtonTexture", "CooldownFrame_Set", "PickupBagFromSlot",
    "ContainerFrameCombinedBags", "hooksecurefunc", "ToggleAllBags",
    "CursorHasItem", "ClearCursor", "DeleteCursorItem", "PlaceAction", "HasAction",
    "GetActionInfo", "GetSpellInfo", "C_Spell", "ChatEdit_InsertLink",
    "AutoStoreGuildBankItem", "GetCurrentGuildBankTab", "C_GamePad", "IsUsingGamepad",
    "C_AddOns", "C_ChatInfo", "C_ClassColor", "C_FriendList", "C_LFGList",
    "C_Map", "C_PartyInfo", "C_Timer", "CancelDuel", "ChatFrameUtil",
    "ChatFrame_AddMessageEventFilter", "ChatFrame_OpenChat", "ChatFrame_SendTell", "CreateFrame", "DEFAULT_CHAT_FRAME", "DeclineGroup",
    "DeclineGuild", "Enum", "GameTooltip", "GetAddOnMetadata", "GetBindingKey",
    "GetBindingAction", "GetCurrentKeyBoardFocus", "SecureHandlerWrapScript", "UnitIsGroupLeader", "UnitIsGroupAssistant",
    "ClearOverrideBindings", "SetOverrideBinding", "SetOverrideBindingClick",
    "GetInventoryItemID", "UnitChannelInfo", "UnitCastingInfo", "UnitIsDeadOrGhost",
    "GetNetStats", "PlayerCastingBarFrame", "CastingBarFrame", "EditModeManagerFrame", "EventRegistry",
    "C_TradeSkillUI", "DoTradeSkill", "GetTradeSkillInfo", "GetTradeskillRepeatCount", "StopTradeSkillRepeat",
    "IsModifierKeyDown", "GetCurrentBindingSet", "SetBinding", "SaveBindings", "C_CVar", "GetCVar",
    "GetChannelName", "ERR_INVITE_PLAYER_S", "ERR_DECLINE_GROUP_S", "GetBuildInfo", "GetCVarBool", "GetCursorPosition", "GetGuildInfo", "GetGuildRosterInfo",
    "GetNumGroupMembers", "GetNumGuildMembers", "GetPlayerInfoByGUID", "GetRealZoneText", "GetSubZoneText",
    "GetTime", "GuildInviteFrame", "InCombatLockdown", "InviteUnit", "IsAddOnLoaded",
    "IsInGuild", "IsInRaid", "Menu", "PlaySound", "RAID_CLASS_COLORS",
    "RegisterStateDriver", "SendChatMessage", "StaticPopup_Hide", "ToggleLFDParentFrame", "TooltipDataProcessor", "UIParent",
    "UISpecialFrames", "UNKNOWNOBJECT", "UnitIsConnected", "UnitClass", "UnitExists", "UnitGUID",
    "UnitGroupRolesAssigned", "UnitIsPlayer", "UnitLevel", "UnitName", "UnitRace",
    "C_UnitAuras", "AuraUtil", "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax",
    "UnitPowerType", "UnitInRange", "UnitIsDead", "UnitIsGhost", "UnitIsAFK", "UnitIsUnit",
    "UnitThreatSituation", "UnitGetIncomingHeals", "UnitGetTotalAbsorbs", "GetRaidTargetIndex",
    "GetRaidRosterInfo", "GetSpecialization", "GetSpecializationInfo", "PowerBarColor",
    "DebuffTypeColor", "CompactPartyFrame", "CompactRaidFrameManager", "CompactRaidFrameContainer",
    "PartyFrame", "UnregisterStateDriver", "RegisterUnitWatch", "UnregisterUnitWatch",
    "SecureUnitButton_OnLoad", "UnitPopup_ShowMenu", "IsInGroup", "GetActiveTalentGroup",
    "date", "geterrorhandler", "issecretvalue", "strsplit", "strtrim",
    "table.unpack", "time", "wipe",
}

files["tests"] = { std = "lua51+luajit", globals = { "_G" } }
