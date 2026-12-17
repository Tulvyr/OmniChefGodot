"""Exports True Words tables to data/rpg/true_words.json and golden results from the Python engine.

Usage: python -I -B -X utf8 tools/export_true_words.py <Python reference folder> <Godot project folder>"""
import sys,json,re,random,unicodedata
from pathlib import Path
ref,proj=sys.argv[1],Path(sys.argv[2]); sys.path.insert(0,ref)
from omnichef.true_words import base as b, models as m, casting as c
from omnichef.true_words.skill_books import get_engine
from omnichef.character import Character
pat=lambda p:p.pattern
th=lambda d:{k:(list(v) if isinstance(v,(tuple,)) else sorted(v) if isinstance(v,(set,frozenset)) else v) for k,v in d.items()}
T={"_about":"True Words rules, exported from the Python omnichef/true_words (base.py, models.py, casting.py). The patterns are case-insensitive regular expressions matched against the spoken phrase; in each list the first match wins.",
"WORD_MANA_UNIT":b.WORD_MANA_UNIT,"BASE_EFFECT_UNIT":b.BASE_EFFECT_UNIT,"MAX_WORDS_PER_VERSE":3,"MAX_TARGET_MANA":8.0,
"SCALE_MANA":dict(b.SCALE_MANA),"DURATION_MANA":dict(b.DURATION_MANA),"COMPLEXITY_MANA":dict(b.COMPLEXITY_MANA),"DELIVERY_MANA":dict(b.DELIVERY_MANA),
"DELIVERY_EFFECT":dict(b.DELIVERY_EFFECT),"DURATION_EFFECT":dict(b.DURATION_EFFECT),
"EFFECT_PRIORITY":list(b.EFFECT_PRIORITY),"EFFECT_SUPPORT":th(b.EFFECT_SUPPORT),
"EFFECT_CUES":[[n,pat(p)] for n,p in b.EFFECT_CUES],
"DELIVERY_PATTERNS":[[n,pat(p)] for n,p in b.DELIVERY_PATTERNS],
"SCALE_PATTERNS":[[n,pat(p)] for n,p in b.SCALE_PATTERNS],
"DURATION_PATTERNS":[[n,pat(p)] for n,p in b.DURATION_PATTERNS],
"COMPLEXITY_MARKERS":[[n,pat(p),w] for n,(w,p) in b.COMPLEXITY_MARKERS.items()],
"DOMAIN_PATTERNS":[[n,pat(p)] for n,p in m.DOMAIN_PATTERNS],"DOMAIN_AUTHORITY":th(m.DOMAIN_AUTHORITY),
"HOSTILE_EFFECTS":sorted(m.HOSTILE_EFFECTS),
"HEALING_REQUIREMENTS":[[n,pat(p),t] for n,t,p in m.HEALING_REQUIREMENTS],
"CUES":{"hostile_body":pat(m.HOSTILE_BODY_CUE),
 "self_delivery":r"\b(?:myself|on me|upon me)\b",
 "targets_other":r"\b(?:enemy|enemies|him|his|her|them|their|target|creature|person|ally|soldier|assassin)\b",
 "targets_many":r"\b(?:all|each|every|everyone|crowd|group|many|whoever|anyone)\b",
 "targets_self":r"\b(?:me|myself|on me|upon me)\b",
 "willing":r"\b(?:willing|consenting|consents?|allows? me|asks? me)\b",
 "caster_is_target":r"\b(?:me|myself|my)\b",
 "load_many":r"\b(?:every|everyone|all|each|whoever|anyone)\b",
 "load_area":r"\b(?:cone|burst|ring|wall|aura)\b",
 "article_list":pat(m._ARTICLE_ENUMERATION),"article":r"\b(?:the|a|an)\s",
 "remote_world":r"\b(?:anywhere(?: in the world)?|anywhere in the world|across the world|other side of the world)\b",
 "remote_far":r"\b(?:far away|distant|across the distance|the distance|beyond)\b",
 "near_obstruction":r"\b(?:behind\s+(?:the\s+)?wall|beyond\s+(?:the\s+)?door)\b",
 "curse":r"\b(?:curse|hex|enchantment)\b"},
"NAME_SENTENCE_STARTERS":sorted(m._NAME_SENTENCE_STARTERS),
"BARRIER_STRENGTH_MULTIPLIER":1.5,
"HOSTILE_BODY_RESISTANCE_MULTIPLIER":1.5,
"_durations":"rounds: how many of the caster's turns a barrier or binding lasts (0 = until its upkeep stops). upkeep: the share of the mana cost paid each round.",
"DURATION_RULES":{"instant":{"rounds":1,"upkeep":0.0},"brief":{"rounds":1,"upkeep":0.0},"sustained":{"rounds":0,"upkeep":0.15},"scene":{"rounds":10,"upkeep":0.10},"long":{"rounds":10,"upkeep":0.08},"permanent":{"rounds":0,"upkeep":0.0}}}
(proj/"data/rpg/true_words.json").write_text(json.dumps(T,indent=2,ensure_ascii=False)+"\n",encoding="utf-8",newline="\n")
e=get_engine(); reg=e.registry
print("words",len(reg.entries),"nonascii",[w.word for w in reg.entries if not w.word.isascii()][:10],"not NFC",sum(unicodedata.normalize("NFC",w.word)!=w.word for w in reg.entries), "spaces",[w.word for w in reg.entries if " " in w.word])
tags=sorted({t for w in reg.entries for t in w.effect_tags}); print(tags)
def w1(tag,lv,n=0):
    L=[w.word for w in reg.entries if tag in w.effect_tags and w.level==lv]; return L[n%len(L)] if L else None
F,F2,H,H2,P,B,V,M=w1("damage",1),w1("damage",2),w1("healing",1),w1("healing",2),w1("protection",1),w1("binding",1),w1("perception",1),w1("movement",1)
P2=w1("protection",2); H3=w1("healing",3)or H2; sp=[w.word for w in reg.entries if w.remote_range_tier>0][:4]; perm=[w.word for w in reg.entries if "permanent" in w.duration_permissions][:2]
print(F,F2,H,H2,H3,P,B,V,M,sp,perm)
ph=[w.word for w in reg.entries]+[
f"{F}, burn the goblin",f"{F} bolt strikes the enemy",f"{F2} blasts every enemy in the room",f"{F} bursts outward in a ring",f"Let {F} and {F2} scorch the crowd; {H} heals me",
f"{H} heal my wound",f"{H} mends his deep wound",f"{H2} cures the poison in her blood",f"{H3} regrow the severed arm",f"{H} removes the curse and heals him",f"{H} heals the ally, the soldier and the creature",
f"{P} shields me",f"{P} forms a barrier around me while I stand",f"{P} wards us for the battle",f"{P2} raises a wall of light",f"{P} guards him until dawn",f"{P} protects me forever",
f"{B} binds the enemy",f"{B} holds him fast for a few minutes",f"{B} seals every enemy until the danger ends",f"{B} holds his heart",
f"{F} burns his blood",f"{F} strikes Orc Chieftain and Goblin King",f"{F} strikes the goblin and the orc",f"{F} burns a wolf, a bear and a boar",
f"{F} destroys the city",f"{F} burns all of the army",f"{F} burns everyone in the kingdom",f"{F} across the distance strikes the enemy",f"{sp[0]} {F} across the distance strikes the enemy",
f"{V} see behind the wall",f"{V} reveals the future",f"{M} moves me",f"Searing {F} strikes",f"{F} on me",f"{F} touch burns him",f"{F} lance pierces the target",f"{F} cone of flame burns several enemies",
f"{F} burns\n{F2} burns\n{H} heals me",f"{F} strikes. {F} strikes. {F} strikes. {F} strikes.",f"{F} heals him",f"{H} burns him",f"{perm[0]} binds him forever" if perm else F,
f"{F} follows him if he moves, only harming the enemy",f"a spark of {F}",f"{F}{F}",f"{F.upper()} BURNS",f"{F.lower()}'s fire burns",
"fire burns him","",f"{F}. no word here",f"{F} {F2} {H} {P}"]
rows=[]
for p in dict.fromkeys(ph):
    try: k=e.analyze(p)
    except b.SpellEngineError as x: rows.append({"phrase":p,"error":type(x).__name__}); continue
    i=k.phrase.intent
    rows.append({"phrase":p,"words":[w.entry_id for w in k.phrase.resolved_words],"effects":list(i.requested_effects),"delivery":i.delivery,"scale":i.scale,"duration":i.duration,"complexity":i.complexity,
     "targeting":i.requested_targeting,"domains":list(i.requested_domains),"missing_domains":list(k.unauthorized_domains),"hostile":i.hostile,"willing":bool(i.requested_willing),"healing_requirement":i.healing_requirement or "",
     "target_load":k.target_load,"mana_cost":k.mana_cost,"powers":dict(k.effect_powers),"unsupported":list(k.unsupported_effects),
     "problems":len(c._validate_calculation_guards(k))})
def mk(level,**s):
    ch=Character("g"); ch.level=level
    for k in ("Strength","Agility","Vitality","Intellect","Will"): ch.base_primary[k]=s.get(k,10)
    for k in ch.base_secondary: ch.base_secondary[k]=s.get(k,0)
    return ch
from omnichef.true_words.engine import scale_calculation_for_caster as sc
casters=[{"level":1,"stats":{"Intellect":10}},{"level":12,"stats":{"Intellect":40,"Mastery":15,"Versatility":8}},{"level":60,"stats":{"Intellect":150,"Mastery":60,"Versatility":33}}]
cast=[]
for q in casters:
    ch=mk(q["level"],**q["stats"])
    for p in [F,f"{F2} blasts every enemy in the room",f"{H} heal my wound",f"{P} wards us for the battle",f"Let {F} and {F2} scorch the crowd; {H} heals me",f"{B} binds the enemy"]:
        k=sc(e.analyze(p),ch)
        cast.append({"level":q["level"],"stats":q["stats"],"phrase":p,"mana_cost":k.mana_cost,"powers":{x.effect_type:x.effective_power for x in b.build_effect_packets(k,ch)}})
res=[]
for s in [{"Will":10},{"Will":35,"Resilience":12},{"Strength":20,"Vitality":17,"Will":4,"Resilience":9}]:
    ch=mk(5,**s); res.append({"stats":s,"resistance":{t:c._hostile_effect_resistance_v13_base(ch,t) for t in("binding","control","transformation","mind")}})
(proj/"tests/true_words").mkdir(exist_ok=True)
(proj/"tests/true_words/golden_spells.json").write_text(json.dumps({"_about":"What the Python True Words engine gives for these phrases. The Godot port must match.","spells":rows,"casts":cast,"resistances":res},indent=1,ensure_ascii=False)+"\n",encoding="utf-8",newline="\n")
print(len(rows),len([r for r in rows if "error" in r]),[ (r["phrase"],r["error"]) for r in rows if "error" in r])
