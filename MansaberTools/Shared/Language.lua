local _, ns = ...

local Language = {}
ns.Language = Language

-- Ordered list of supported language / script codes for UI rendering & iteration
Language.LANGUAGES = {
    { code = "EN", label = "English", kind = "latin" },
    { code = "ES", label = "Spanish", kind = "latin" },
    { code = "PT", label = "Portuguese", kind = "latin" },
    { code = "FR", label = "French", kind = "latin" },
    { code = "DE", label = "German", kind = "latin" },
    { code = "PL", label = "Polish", kind = "latin" },
    { code = "IT", label = "Italian", kind = "latin" },
    { code = "TR", label = "Turkish", kind = "latin" },
    { code = "RU", label = "Cyrillic (RU/UK)", kind = "script" },
    { code = "CJK", label = "CJK (ZH/JA/KO)", kind = "script" },
    { code = "AR", label = "Arabic", kind = "script" },
    { code = "HE", label = "Hebrew", kind = "script" },
    { code = "EL", label = "Greek", kind = "script" },
    { code = "TH", label = "Thai", kind = "script" },
}

local LATIN_LANGS = { "EN", "ES", "PT", "FR", "DE", "PL", "IT", "TR" }
local SCRIPT_LANGS = { RU = true, CJK = true, AR = true, HE = true, EL = true, TH = true }

-- Universal WoW jargon ignored by language detection so neutral ads/whispers stay UNCLEAR
local NEUTRAL_TOKENS = {
    inv = true, invite = true, dps = true, tank = true, tanks = true, heal = true, heals = true, healer = true, healers = true,
    lfg = true, lfm = true, omw = true, rdy = true, wtb = true, wts = true, wtt = true,
    mt = true, ot = true, dd = true, aoe = true, cc = true,
    prot = true, fury = true, arms = true, holy = true, disc = true, shadow = true,
    resto = true, feral = true, ret = true, ele = true, enh = true, boomkin = true,
    mage = true, mages = true, rogue = true, rogues = true, warlock = true, warlocks = true,
    hunter = true, hunters = true, warrior = true, warriors = true,
    priest = true, priests = true, paladin = true, paladins = true, druid = true, druids = true,
    shaman = true, shamans = true, lock = true, locks = true, warr = true, pally = true,
    dm = true, wc = true, sfk = true, bfd = true, sm = true, rfk = true, rfd = true,
    ulda = true, zf = true, mara = true, st = true, brd = true, lbrs = true, ubrs = true,
    scholo = true, strat = true, mc = true, bwl = true, ony = true, zg = true, aq = true, aq20 = true, aq40 = true, naxx = true,
    raid = true, raids = true, pvp = true, pve = true, bg = true, bgs = true, bis = true,
    gdkp = true, dkp = true, epgp = true, sr = true, ms = true, os = true, lc = true,
    discord = true, est = true, pst = true, cst = true, mst = true, cet = true, utc = true, gmt = true,
    eu = true, na = true, us = true, oce = true, br = true,
    gg = true, gl = true, hf = true, afk = true, brb = true, ok = true, okay = true,
    wow = true, pm = true, am = true,
}

-- Recruitment-focused high-signal phrases (ASCII-folded)
local PHRASES = {
    EN = {
        { pattern = "%f[%a]is recruiting%f[%A]", label = "is recruiting" },
        { pattern = "%f[%a]now recruiting%f[%A]", label = "now recruiting" },
        { pattern = "%f[%a]looking for%f[%A]", label = "looking for" },
        { pattern = "%f[%a]server time%f[%A]", label = "server time" },
        { pattern = "%f[%a]raid times?%f[%A]", label = "raid times" },
        { pattern = "%f[%a]raid nights?%f[%A]", label = "raid nights" },
        { pattern = "%f[%a]loot council%f[%A]", label = "loot council" },
        { pattern = "%f[%a]soft reserve%f[%A]", label = "soft reserve" },
        { pattern = "%f[%a]all classes%f[%A]", label = "all classes" },
        { pattern = "%f[%a]all levels%f[%A]", label = "all levels" },
        { pattern = "%f[%a]everyone welcome%f[%A]", label = "everyone welcome" },
        { pattern = "%f[%a]whisper for%f[%A]", label = "whisper for" },
        { pattern = "%f[%a]pst for%f[%A]", label = "pst for" },
        { pattern = "%f[%a]on my way%f[%A]", label = "on my way" },
        { pattern = "%f[%a]still need%f[%A]", label = "still need" },
        { pattern = "%f[%a]semi%-?hardcore%f[%A]", label = "semi-hardcore" },
    },
    ES = {
        { pattern = "%f[%a]hermandad%s+%a+%f[%A]", label = "hermandad ..." },
        { pattern = "%f[%a]recluta%s+gente%f[%A]", label = "recluta gente" },
        { pattern = "%f[%a]reclutando%s+gente%f[%A]", label = "reclutando gente" },
        { pattern = "%f[%a]buscamos%s+gente%f[%A]", label = "buscamos gente" },
        { pattern = "%f[%a]todas las clases%f[%A]", label = "todas las clases" },
        { pattern = "%f[%a]todos los niveles%f[%A]", label = "todos los niveles" },
        { pattern = "%f[%a]habla hispana%f[%A]", label = "habla hispana" },
        { pattern = "%f[%a]hora servidor%f[%A]", label = "hora servidor" },
        { pattern = "%f[%a]por favor%f[%A]", label = "por favor" },
        { pattern = "%f[%a]buen ambiente%f[%A]", label = "buen ambiente" },
        { pattern = "%f[%a]mas info%f[%A]", label = "mas info" },
        { pattern = "%f[%a]unete a%f[%A]", label = "unete a" },
    },
    PT = {
        { pattern = "%f[%a]guilda%s+br%f[%A]", label = "guilda br" },
        { pattern = "%f[%a]guilda%s+brasileira%f[%A]", label = "guilda brasileira" },
        { pattern = "%f[%a]estamos recrutando%f[%A]", label = "estamos recrutando" },
        { pattern = "%f[%a]recrutando jogadores%f[%A]", label = "recrutando jogadores" },
        { pattern = "%f[%a]todas as classes%f[%A]", label = "todas as classes" },
        { pattern = "%f[%a]todos os niveis%f[%A]", label = "todos os niveis" },
        { pattern = "%f[%a]horario de brasilia%f[%A]", label = "horario de brasilia" },
        { pattern = "%f[%a]mais info%f[%A]", label = "mais info" },
        { pattern = "%f[%a]chama no%f[%A]", label = "chama no" },
        { pattern = "%f[%a]bom dia%f[%A]", label = "bom dia" },
        { pattern = "%f[%a]boa noite%f[%A]", label = "boa noite" },
    },
    FR = {
        { pattern = "%f[%a]guilde%s+fr%f[%A]", label = "guilde fr" },
        { pattern = "%f[%a]guilde%s+francophone%f[%A]", label = "guilde francophone" },
        { pattern = "%f[%a]recrute%s+des%f[%A]", label = "recrute des" },
        { pattern = "%f[%a]recrute%s+pour%f[%A]", label = "recrute pour" },
        { pattern = "%f[%a]toutes classes%f[%A]", label = "toutes classes" },
        { pattern = "%f[%a]tous niveaux%f[%A]", label = "tous niveaux" },
        { pattern = "%f[%a]bonne ambiance%f[%A]", label = "bonne ambiance" },
        { pattern = "%f[%a]soirs de raid%f[%A]", label = "soirs de raid" },
        { pattern = "%f[%a]pour plus%f[%A]", label = "pour plus" },
        { pattern = "%f[%a]pas de souci%f[%A]", label = "pas de souci" },
    },
    DE = {
        { pattern = "%f[%a]deutsche%s+gilde%f[%A]", label = "deutsche gilde" },
        { pattern = "%f[%a]deutschsprachige%s+gilde%f[%A]", label = "deutschsprachige gilde" },
        { pattern = "%f[%a]sucht%s+verstaerkung%f[%A]", label = "sucht verstaerkung" },
        { pattern = "%f[%a]sucht%s+verstarkung%f[%A]", label = "sucht verstarkung" },
        { pattern = "%f[%a]sucht%s+noch%f[%A]", label = "sucht noch" },
        { pattern = "%f[%a]alle klassen%f[%A]", label = "alle klassen" },
        { pattern = "%f[%a]alle level%f[%A]", label = "alle level" },
        { pattern = "%f[%a]bei interesse%f[%A]", label = "bei interesse" },
        { pattern = "%f[%a]meldet euch%f[%A]", label = "meldet euch" },
        { pattern = "%f[%a]kein problem%f[%A]", label = "kein problem" },
    },
    PL = {
        { pattern = "%f[%a]polska%s+gildia%f[%A]", label = "polska gildia" },
        { pattern = "%f[%a]gildia%s+rekrutuje%f[%A]", label = "gildia rekrutuje" },
        { pattern = "%f[%a]szukamy%s+graczy%f[%A]", label = "szukamy graczy" },
        { pattern = "%f[%a]wszystkie klasy%f[%A]", label = "wszystkie klasy" },
        { pattern = "%f[%a]mila atmosfera%f[%A]", label = "mila atmosfera" },
        { pattern = "%f[%a]zapraszamy%s+na%f[%A]", label = "zapraszamy na" },
    },
    IT = {
        { pattern = "%f[%a]gilda%s+italiana%f[%A]", label = "gilda italiana" },
        { pattern = "%f[%a]gilda%s+ita%f[%A]", label = "gilda ita" },
        { pattern = "%f[%a]recluta%s+giocatori%f[%A]", label = "recluta giocatori" },
        { pattern = "%f[%a]cerchiamo%s+giocatori%f[%A]", label = "cerchiamo giocatori" },
        { pattern = "%f[%a]tutte le classi%f[%A]", label = "tutte le classi" },
    },
    TR = {
        { pattern = "%f[%a]turk%s+guild%f[%A]", label = "turk guild" },
        { pattern = "%f[%a]turk%s+lonca%f[%A]", label = "turk lonca" },
        { pattern = "%f[%a]oyuncu%s+ariyoruz%f[%A]", label = "oyuncu ariyoruz" },
        { pattern = "%f[%a]alim%s+aciktir%f[%A]", label = "alim aciktir" },
    },
}

-- Extra conversational whisper phrases used only by DetectApplicant
local WHISPER_PHRASES = {
    EN = {
        { pattern = "%f[%a]on the way%f[%A]", label = "on the way" },
        { pattern = "%f[%a]can summon%f[%A]", label = "can summon" },
        { pattern = "%f[%a]got summons?%f[%A]", label = "got summons" },
        { pattern = "%f[%a]still looking%f[%A]", label = "still looking" },
        { pattern = "%f[%a]any room%f[%A]", label = "any room" },
        { pattern = "%f[%a]got room%f[%A]", label = "got room" },
        { pattern = "%f[%a]good to go%f[%A]", label = "good to go" },
        { pattern = "%f[%a]ready to go%f[%A]", label = "ready to go" },
        { pattern = "%f[%a]right outside%f[%A]", label = "right outside" },
        { pattern = "%f[%a]at the stone%f[%A]", label = "at the stone" },
        { pattern = "%f[%a]can tank%f[%A]", label = "can tank" },
        { pattern = "%f[%a]can heal%f[%A]", label = "can heal" },
        { pattern = "%f[%a]can dps%f[%A]", label = "can dps" },
        { pattern = "%f[%a]inv pl[sz]%f[%A]", label = "inv pls" },
        { pattern = "%f[%a]inv please%f[%A]", label = "inv please" },
        { pattern = "%f[%a]no problem%f[%A]", label = "no problem" },
    },
    ES = {
        { pattern = "%f[%a]no hablo%f[%A]", label = "no hablo" },
        { pattern = "%f[%a]me invitas%f[%A]", label = "me invitas" },
        { pattern = "%f[%a]hay espacio%f[%A]", label = "hay espacio" },
        { pattern = "%f[%a]hay lugar%f[%A]", label = "hay lugar" },
        { pattern = "%f[%a]en camino%f[%A]", label = "en camino" },
        { pattern = "%f[%a]estoy list[oa]%f[%A]", label = "estoy listo" },
        { pattern = "%f[%a]muchas gracias%f[%A]", label = "muchas gracias" },
    },
    PT = {
        { pattern = "%f[%a]nao falo%f[%A]", label = "nao falo" },
        { pattern = "%f[%a]pode convidar%f[%A]", label = "pode convidar" },
        { pattern = "%f[%a]tem vaga%f[%A]", label = "tem vaga" },
        { pattern = "%f[%a]estou indo%f[%A]", label = "estou indo" },
        { pattern = "%f[%a]muito obrigado%f[%A]", label = "muito obrigado" },
    },
    DE = {
        { pattern = "%f[%a]noch platz%f[%A]", label = "noch platz" },
        { pattern = "%f[%a]platz frei%f[%A]", label = "platz frei" },
        { pattern = "%f[%a]suche gruppe%f[%A]", label = "suche gruppe" },
        { pattern = "%f[%a]bin bereit%f[%A]", label = "bin bereit" },
        { pattern = "%f[%a]bin unterwegs%f[%A]", label = "bin unterwegs" },
    },
    FR = {
        { pattern = "%f[%a]de la place%f[%A]", label = "de la place" },
        { pattern = "%f[%a]place dispo%f[%A]", label = "place dispo" },
        { pattern = "%f[%a]je peux%f[%A]", label = "je peux" },
        { pattern = "%f[%a]je suis%f[%A]", label = "je suis" },
        { pattern = "%f[%a]en route%f[%A]", label = "en route" },
    },
}

-- Extra conversational whisper tokens used only by DetectApplicant
local WHISPER_DICT = {
    EN = {
        hey = true, hi = true, hello = true, yo = true, sup = true, ready = true,
        outside = true, inside = true, here = true, coming = true, heading = true,
        group = true, party = true, run = true, runs = true, room = true, full = true,
        still = true, geared = true, fresh = true, summon = true, summons = true,
        yes = true, yep = true, yeah = true, sure = true, nope = true, nah = true,
        my = true, me = true, im = true, ill = true, ive = true, got = true, right = true, now = true,
        bro = true, dude = true, mate = true, buddy = true, guys = true, thx = true, ty = true,
    },
    ES = {
        amigo = true, amigos = true, compa = true, wey = true, porfa = true, porfavor = true,
        invita = true, invitame = true, grupo = true, tanque = true, sanador = true,
        soy = true, estoy = true, listo = true, lista = true, voy = true, puedo = true,
        quiero = true, necesito = true, tengo = true, vamos = true, dale = true, claro = true,
        jaja = true, jajaja = true, aqui = true, fuera = true, afuera = true, xfa = true,
    },
    PT = {
        oi = true, eae = true, mano = true, cara = true, meu = true, irmao = true,
        convida = true, cura = true, sou = true, estou = true, pronto = true, pronta = true,
        indo = true, posso = true, quero = true, preciso = true, tenho = true,
        obg = true, vlw = true, blz = true, tmj = true, kkkk = true, kkkkk = true, pfv = true,
    },
    DE = {
        suche = true, gruppe = true, heiler = true, bin = true, bereit = true, komme = true,
        gerne = true, kann = true, frei = true, dabei = true, geht = true, nein = true,
        nicht = true, auch = true, oder = true, aber = true, hier = true, unterwegs = true,
        tanken = true, heilen = true, braucht = true,
    },
    FR = {
        coucou = true, slt = true, bjr = true, dispo = true, soin = true, soigneur = true,
        je = true, suis = true, pret = true, prete = true, arrive = true, svp = true, stp = true,
        place = true, non = true, pas = true, ici = true, devant = true, invitez = true,
        mdr = true, tkt = true, dsl = true, desole = true, mec = true, pote = true,
    },
}

-- Token dictionaries per language (ASCII-folded lowercase)
local DICT = {
    EN = {
        the = true, ["and"] = true, ["for"] = true, with = true, from = true, that = true, this = true,
        our = true, we = true, are = true, your = true, you = true, all = true, new = true,
        have = true, has = true, need = true, want = true, can = true, join = true, welcome = true,
        recruiting = true, recruitment = true, guild = true, raiding = true, progression = true,
        roster = true, core = true, schedule = true, casual = true, hardcore = true, social = true,
        leveling = true, friendly = true, active = true, mature = true, chill = true, relaxed = true,
        whisper = true, pst = true, apply = true, spots = true, spot = true, open = true, classes = true,
        members = true, players = true, people = true, community = true, nights = true, days = true,
        tuesday = true, wednesday = true, thursday = true, friday = true, saturday = true, sunday = true, monday = true,
        tues = true, weds = true, thurs = true, weekly = true, cleared = true, clearing = true,
        please = true, pls = true, plz = true, thanks = true, looking = true, seeking = true,
        building = true, growing = true, helpful = true, dungeon = true, dungeons = true,
        english = true, speaking = true, voice = true, required = true, optional = true,
        vanguard = true, knights = true, knight = true, order = true, fellowship = true,
        brotherhood = true, guardians = true, shadows = true, council = true, iron = true,
        silver = true, crimson = true, dawn = true, dusk = true, storm = true, frost = true,
        wolves = true, dragons = true, blades = true, crusade = true, raiders = true, legends = true,
    },
    ES = {
        hola = true, buenas = true, buenos = true, que = true, para = true, con = true, sin = true,
        los = true, las = true, del = true, por = true, somos = true, estamos = true, buscamos = true,
        hermandad = true, recluta = true, reclutando = true, reclutamiento = true, raideo = true,
        raidear = true, banda = true, bandas = true, mazmorra = true, mazmorras = true,
        horario = true, horarios = true, servidor = true, gente = true, jugadores = true,
        clases = true, niveles = true, nivel = true, todos = true, todas = true, activos = true,
        activa = true, activo = true, amistosa = true, buen = true, ambiente = true, progreso = true,
        unete = true, interesados = true, susurrar = true, susurra = true, whispear = true,
        espacio = true, cupo = true, cupos = true, comunidad = true, divertido = true,
        lunes = true, martes = true, miercoles = true, jueves = true, viernes = true, sabado = true, domingo = true,
        latino = true, latinos = true, latam = true, hispano = true, hispanos = true, hispana = true,
        espanol = true, espanoles = true, espana = true, mexico = true, argentina = true, chile = true, colombia = true,
        caballeros = true, guerreros = true, guardianes = true, sombras = true, sangre = true,
        fuego = true, hielo = true, noche = true, muerte = true, reino = true, cruzada = true,
        leyenda = true, leyendas = true, lobos = true, dragones = true, gracias = true,
    },
    PT = {
        ola = true, fala = true, galera = true, pessoal = true, estamos = true, procurando = true,
        guilda = true, irmandade = true, recrutando = true, recrutamento = true, recruta = true,
        jogadores = true, horario = true, horarios = true, brasilia = true, servidor = true,
        interessados = true, sussurrar = true, sussurre = true, chama = true, convite = true,
        vaga = true, vagas = true, ativa = true, ativo = true, amigavel = true, comunidade = true,
        masmorra = true, masmorras = true, todos = true, todas = true, niveis = true,
        segunda = true, terca = true, quarta = true, quinta = true, sexta = true, sabado = true, domingo = true,
        brasil = true, brazil = true, brasileiro = true, brasileiros = true, brasileira = true,
        portugal = true, portugues = true, portuguesa = true, tuga = true, tugas = true,
        cavaleiros = true, guerreiros = true, guardioes = true, sombrio = true, noite = true,
        obrigado = true, valeu = true, bora = true, com = true, sem = true, dos = true, das = true,
        pra = true, nao = true, tambem = true, voce = true, voces = true,
    },
    FR = {
        salut = true, bonjour = true, bonsoir = true, pour = true, avec = true, sans = true,
        les = true, des = true, une = true, nous = true, sommes = true, cherche = true, recherche = true,
        guilde = true, recrute = true, recrutement = true, joueurs = true, joueur = true,
        soirs = true, soir = true, horaires = true, horaire = true, ambiance = true,
        rejoignez = true, rejoindre = true, wisp = true, francophone = true, francophones = true,
        francais = true, francaise = true, france = true, quebec = true, quebecois = true,
        donjon = true, donjons = true, toutes = true, tous = true, niveaux = true, niveau = true,
        lundi = true, mardi = true, mercredi = true, jeudi = true, vendredi = true, samedi = true, dimanche = true,
        familiale = true, detente = true, progres = true, avancer = true, entraide = true,
        gardiens = true, chevaliers = true, guerriers = true, ombres = true, confrerie = true,
        merci = true, oui = true, aussi = true, mais = true, besoin = true,
    },
    DE = {
        moin = true, hallo = true, servus = true, und = true, mit = true, fuer = true, fur = true,
        der = true, die = true, das = true, den = true, dem = true, ein = true, eine = true,
        wir = true, sind = true, sucht = true, suchen = true, rekrutiert = true, rekrutierung = true,
        gilde = true, raidtage = true, raidzeiten = true, spieler = true, leute = true,
        mitglieder = true, verstaerkung = true, verstarkung = true, gemeinschaft = true,
        interesse = true, meldet = true, melden = true, anfaenger = true, anfanger = true,
        deutsch = true, deutsche = true, deutschsprachige = true, deutschland = true, german = true,
        klassen = true, alle = true, gemeinsam = true, entspannt = true, freundlich = true,
        montag = true, dienstag = true, mittwoch = true, donnerstag = true, freitag = true, samstag = true, sonntag = true,
        garde = true, ritter = true, waechter = true, wachter = true, krieger = true, schatten = true,
        bruderschaft = true, drachen = true, bitte = true, danke = true, noch = true, platz = true,
    },
    PL = {
        czesc = true, witam = true, szukamy = true, szuka = true, gildia = true, rekrutuje = true,
        rekrutacja = true, polska = true, polski = true, polskich = true, polacy = true,
        graczy = true, zapraszamy = true, rajdy = true, rajdowe = true, rajdowanie = true,
        atmosfera = true, mila = true, aktywna = true, aktywnych = true, wspolne = true,
        wszystkie = true, klasy = true, poziom = true, szept = true, priv = true,
        poniedzialek = true, wtorek = true, sroda = true, czwartek = true, piatek = true, sobota = true, niedziela = true,
        dla = true, oraz = true, jest = true, ludzi = true, chetnych = true,
    },
    IT = {
        ciao = true, salve = true, gilda = true, italiana = true, italiani = true, ita = true,
        recluta = true, reclutamento = true, cerca = true, cerchiamo = true, giocatori = true,
        classi = true, livelli = true, orari = true, sere = true, sera = true, benvenuti = true,
        attiva = true, amichevole = true, gruppo = true, insieme = true, per = true, con = true,
        lunedi = true, martedi = true, mercoledi = true, giovedi = true, venerdi = true, sabato = true, domenica = true,
        grazie = true, siamo = true, tutte = true, tutti = true,
    },
    TR = {
        merhaba = true, selam = true, turk = true, turkce = true, lonca = true, loncamiz = true,
        ariyoruz = true, alim = true, alimi = true, aciktir = true, oyuncular = true, oyuncu = true,
        katilmak = true, bekleriz = true, aktif = true, arkadas = true, arkadaslar = true,
        herkes = true, tum = true, siniflar = true, gunleri = true, saat = true, icin = true,
        pazartesi = true, sali = true, carsamba = true, persembe = true, cuma = true, cumartesi = true, pazar = true,
    },
}

-- Short prepositions/articles with light weight to avoid single-word false positives
local SOFT_TOKENS = {
    de = "ES", la = "ES", el = "ES", le = "FR", un = "ES",
    ["do"] = "PT", da = "PT", os = "PT", as = "PT",
    ja = "DE", di = "IT", il = "IT", na = "PL",
}

local function DetectScriptsAndDiacritics(str)
    local hits = {}
    if not str or str == "" then return hits end
    local clean = ns.StripFormatting(str)

    if ns.HasCyrillic(clean) then table.insert(hits, { lang = "RU", pts = 4.5, label = "Cyrillic script" }) end
    if ns.HasCJK(clean) then table.insert(hits, { lang = "CJK", pts = 4.5, label = "CJK script" }) end
    if clean:find("[\216-\219][\128-\191]") then table.insert(hits, { lang = "AR", pts = 4.5, label = "Arabic script" }) end
    if clean:find("\215[\144-\186]") then table.insert(hits, { lang = "HE", pts = 4.5, label = "Hebrew script" }) end
    if clean:find("\206[\145-\191]") or clean:find("\207[\128-\143]") then table.insert(hits, { lang = "EL", pts = 4.5, label = "Greek script" }) end
    if clean:find("\224[\184-\185][\128-\191]") then table.insert(hits, { lang = "TH", pts = 4.5, label = "Thai script" }) end

    if ns.HasSpanish(clean) then table.insert(hits, { lang = "ES", pts = 2.6, label = "ES chars" }) end
    if ns.HasPortuguese(clean) then table.insert(hits, { lang = "PT", pts = 2.6, label = "PT chars" }) end
    if ns.HasGerman(clean) then table.insert(hits, { lang = "DE", pts = 2.6, label = "DE chars" }) end
    if clean:find("\197\130") or clean:find("\197\129")
        or clean:find("\197\155") or clean:find("\197\154")
        or clean:find("\196\135") or clean:find("\196\134")
        or clean:find("\197\188") or clean:find("\197\187")
        or clean:find("\197\186") or clean:find("\197\185")
        or clean:find("\197\132") or clean:find("\197\131")
        or clean:find("\196\133") or clean:find("\196\132")
        or clean:find("\196\153") or clean:find("\196\152")
    then
        table.insert(hits, { lang = "PL", pts = 2.6, label = "PL chars" })
    end
    if clean:find("\196\159") or clean:find("\196\158")
        or clean:find("\197\159") or clean:find("\197\158")
        or clean:find("\196\177") or clean:find("\196\176")
    then
        table.insert(hits, { lang = "TR", pts = 2.6, label = "TR chars" })
    end

    return hits
end

local function AddScore(scores, evidence, lang, pts, label)
    scores[lang] = (scores[lang] or 0) + pts
    if not evidence[lang] then evidence[lang] = {} end
    if #evidence[lang] < 8 then table.insert(evidence[lang], label) end
end

local function ScanText(rawText, weight, scores, evidence, includeWhisper)
    if not rawText or rawText == "" then return end

    for _, h in ipairs(DetectScriptsAndDiacritics(rawText)) do
        AddScore(scores, evidence, h.lang, h.pts * weight, h.label)
    end

    local folded = ns.FoldLatin(rawText, true)

    local function scanPhraseTable(tbl)
        for _, lang in ipairs(LATIN_LANGS) do
            local plist = tbl[lang]
            if plist then
                for _, p in ipairs(plist) do
                    if folded:find(p.pattern) then
                        local basePts = (lang == "EN") and 2.2 or 2.8
                        AddScore(scores, evidence, lang, basePts * weight, '"' .. p.label .. '"')
                    end
                end
            end
        end
    end

    scanPhraseTable(PHRASES)
    if includeWhisper then scanPhraseTable(WHISPER_PHRASES) end

    local seen = {}
    for token in folded:gmatch("[a-z']+") do
        local t = token:gsub("'", "")
        if #t >= 2 and not NEUTRAL_TOKENS[t] and not seen[t] then
            seen[t] = true
            local matchedAny = false
            for _, lang in ipairs(LATIN_LANGS) do
                if DICT[lang][t] or (includeWhisper and WHISPER_DICT[lang] and WHISPER_DICT[lang][t]) then
                    local pts = (lang == "EN") and 1.0 or 1.4
                    AddScore(scores, evidence, lang, pts * weight, t)
                    matchedAny = true
                end
            end
            if not matchedAny and SOFT_TOKENS[t] then
                AddScore(scores, evidence, SOFT_TOKENS[t], 0.45 * weight, t)
            end
        end
    end
end

local function Summarize(scores, evidence)
    local topLang, topScore = nil, 0
    local secondLang, secondScore = nil, 0
    for lang, pts in pairs(scores) do
        if pts > topScore then
            secondLang, secondScore = topLang, topScore
            topLang, topScore = lang, pts
        elseif pts > secondScore then
            secondLang, secondScore = lang, pts
        end
    end

    local classification, primaryLang = "UNCLEAR", nil
    if topLang then
        if SCRIPT_LANGS[topLang] and topScore >= 3.0 then
            classification, primaryLang = "STRONG", topLang
        elseif topScore >= 3.0 and (secondScore == 0 or topScore >= secondScore * 1.35) then
            classification, primaryLang = "STRONG", topLang
        elseif topScore >= 1.8 and topScore > secondScore then
            classification, primaryLang = "POSSIBLE", topLang
        elseif topScore >= 1.8 and secondScore >= 1.5 then
            classification, primaryLang = "MIXED", topLang
        end
    end

    return {
        classification = classification,
        primaryLang = primaryLang,
        primaryScore = topScore,
        runnerUpLang = secondLang,
        runnerUpScore = secondScore,
        scores = scores,
        evidence = evidence,
    }
end

function Language:Detect(message, guildName)
    local scores, evidence = {}, {}
    ScanText(message, 1.0, scores, evidence, false)
    if guildName and guildName ~= "" then
        ScanText(guildName, 0.75, scores, evidence, false)
    end
    return Summarize(scores, evidence)
end

-- Lightweight whisper + guild detection for LFG applicants.
function Language:DetectApplicant(whispers, guildName)
    local scores, evidence = {}, {}
    if whispers and #whispers > 0 then
        local parts = {}
        for i = 1, #whispers do
            if whispers[i].text then parts[#parts + 1] = whispers[i].text end
        end
        if #parts > 0 then
            ScanText(table.concat(parts, " "), 1.2, scores, evidence, true)
        end
    end
    if guildName and guildName ~= "" then
        ScanText(guildName, 0.9, scores, evidence, true)
    end
    return Summarize(scores, evidence)
end

local function MeetsConfidence(classification, minConfidence)
    if minConfidence == "POSSIBLE" then
        return classification == "STRONG" or classification == "POSSIBLE"
    end
    return classification == "STRONG"
end

function Language:ShouldFlag(detection, langCfg)
    if not detection or not langCfg or not langCfg.enabled then
        return false, nil, nil
    end
    local mode = langCfg.mode or "blocklist"
    local minConf = langCfg.minConfidence or "STRONG"

    if mode == "blocklist" then
        local blocked = langCfg.blocked or {}
        for scriptCode in pairs(SCRIPT_LANGS) do
            if blocked[scriptCode] and (detection.scores[scriptCode] or 0) >= 3.0 then
                return true, scriptCode, "Detected " .. scriptCode .. " script"
            end
        end
        if detection.primaryLang and blocked[detection.primaryLang] then
            if MeetsConfidence(detection.classification, minConf) then
                return true, detection.primaryLang, string.format("Language %s (%s, score %.1f)", detection.primaryLang, detection.classification, detection.primaryScore)
            end
            if detection.classification == "MIXED" and detection.primaryScore >= 3.5 then
                return true, detection.primaryLang, string.format("Language %s (MIXED, score %.1f)", detection.primaryLang, detection.primaryScore)
            end
        end
        return false, nil, nil
    elseif mode == "allowlist" then
        local allowed = langCfg.allowed or { EN = true }
        if not detection.primaryLang or not MeetsConfidence(detection.classification, minConf) then
            return false, nil, nil
        end
        if not allowed[detection.primaryLang] then
            return true, detection.primaryLang, string.format("Non-allowed language %s (%s, score %.1f)", detection.primaryLang, detection.classification, detection.primaryScore)
        end
        return false, nil, nil
    end

    return false, nil, nil
end

function Language:GetLabel(code)
    for _, item in ipairs(self.LANGUAGES) do
        if item.code == code then return item.label end
    end
    return tostring(code)
end
