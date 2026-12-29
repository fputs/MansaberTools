local _, ns = ...

-- Shared UTF-8 Latin folding, script checks, and withdrawal text patterns.
local UTF8_FOLD = {
    ["\195\160"] = "a", ["\195\161"] = "a", ["\195\162"] = "a", ["\195\163"] = "a", ["\195\164"] = "a", ["\195\165"] = "a",
    ["\195\128"] = "a", ["\195\129"] = "a", ["\195\130"] = "a", ["\195\131"] = "a", ["\195\132"] = "a", ["\195\133"] = "a",
    ["\195\167"] = "c", ["\195\135"] = "c",
    ["\195\168"] = "e", ["\195\169"] = "e", ["\195\170"] = "e", ["\195\171"] = "e",
    ["\195\136"] = "e", ["\195\137"] = "e", ["\195\138"] = "e", ["\195\139"] = "e",
    ["\195\172"] = "i", ["\195\173"] = "i", ["\195\174"] = "i", ["\195\175"] = "i",
    ["\195\140"] = "i", ["\195\141"] = "i", ["\195\142"] = "i", ["\195\143"] = "i",
    ["\195\177"] = "n", ["\195\145"] = "n",
    ["\195\178"] = "o", ["\195\179"] = "o", ["\195\180"] = "o", ["\195\181"] = "o", ["\195\182"] = "o", ["\195\184"] = "o",
    ["\195\146"] = "o", ["\195\147"] = "o", ["\195\148"] = "o", ["\195\149"] = "o", ["\195\150"] = "o", ["\195\152"] = "o",
    ["\195\166"] = "ae", ["\195\134"] = "ae", -- æ / Æ
    ["\197\147"] = "oe", ["\197\146"] = "oe", -- œ / Œ
    ["\195\185"] = "u", ["\195\186"] = "u", ["\195\187"] = "u", ["\195\188"] = "u",
    ["\195\153"] = "u", ["\195\154"] = "u", ["\195\155"] = "u", ["\195\156"] = "u",
    ["\195\159"] = "ss", -- ß
}

local extra = {
    ["\196\133"] = "a", ["\196\132"] = "a", -- ą / Ą
    ["\196\135"] = "c", ["\196\134"] = "c", -- ć / Ć
    ["\196\153"] = "e", ["\196\152"] = "e", -- ę / Ę
    ["\196\159"] = "g", ["\196\158"] = "g", -- ğ / Ğ
    ["\196\177"] = "i", ["\196\176"] = "i", -- ı / İ
    ["\197\130"] = "l", ["\197\129"] = "l", -- ł / Ł
    ["\197\132"] = "n", ["\197\131"] = "n", -- ń / Ń
    ["\197\155"] = "s", ["\197\154"] = "s", -- ś / Ś
    ["\197\159"] = "s", ["\197\158"] = "s", -- ş / Ş
    ["\197\188"] = "z", ["\197\187"] = "z", ["\197\186"] = "z", ["\197\185"] = "z", -- ż/Ż/ź/Ź
}

function ns.FoldLatin(str, extended)
    local clean = ns.StripFormatting(str)
    local pattern = extended and "[\195\196\197][\128-\191]" or "[\195\197][\128-\191]"
    clean = clean:gsub(pattern, function(seq)
        return UTF8_FOLD[seq] or (extended and extra[seq]) or " "
    end)
    return string.lower(clean)
end

function ns.HasCyrillic(clean)
    return clean:find("\208[\144-\191]") or clean:find("\209[\128-\143]")
end

function ns.HasCJK(clean)
    return clean:find("[\227-\237][\128-\191][\128-\191]")
end

function ns.HasSpanish(clean)
    return clean:find("\194\191") or clean:find("\194\161") or clean:find("\195\177") or clean:find("\195\145")
end

function ns.HasPortuguese(clean)
    return clean:find("\195\163") or clean:find("\195\131") or clean:find("\195\181") or clean:find("\195\149")
end

function ns.HasGerman(clean)
    return clean:find("\195\159")
end

local WITHDRAW_PATTERNS = {
    "%f[%a]nvm%f[%A]",
    "never%s*mind",
    "found%s+a?%s*group",
    "found%s+one",
    "found%s+another",
    "got%s+a?%s*group",
    "got%s+an?%s*inv",
    -- Must not match "already inside" / "already in BRD" (those are ready applicants)
    "already%s+in%s+a%s+group",
    "already%s+in%s+one",
    "already%s+in%s+another",
    "already%s+got",
    "already%s+found",
    "no%s+longer%s+need",
}

function ns.IsWithdrawMessage(text)
    local lower = string.lower(text or "")
    for i = 1, #WITHDRAW_PATTERNS do
        if lower:find(WITHDRAW_PATTERNS[i]) then
            return true
        end
    end
    return false
end
