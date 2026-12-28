use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::io::{self, BufRead};

const GOALS: [&str; 5] = ["Wealth", "Faith", "Equality", "Power", "Discovery"];
const MOVES: [&str; 12] = [
    "Trade", "Swindle", "Invest", "Preach", "Collect", "Organise", "Share", "Campaign", "Dam",
    "Study", "Irrigate", "Work",
];
// A mixed late-medieval trading valley. Keep the naming stream separate
// from both the economy RNG and the character's temperament/goal index.
const NAMES: &[&str] = &[
    "Aldwin",
    "Beatrice",
    "Hugh",
    "Matilda",
    "Giles",
    "Agnes",
    "Martin",
    "Cecily",
    "Edmund",
    "Joan",
    "Walter",
    "Alice",
    "Geoffrey",
    "Isabel",
    "Simon",
    "Margery",
    "Thomas",
    "Avice",
    "Anselm",
    "Eleanor",
    "Gervase",
    "Maud",
    "Nicholas",
    "Emma",
    "Roland",
    "Clara",
    "Hugo",
    "Sabine",
    "Friedrich",
    "Greta",
    "Otto",
    "Elisabet",
    "Konrad",
    "Hilde",
    "Pieter",
    "Katrin",
    "Willem",
    "Adelheid",
    "Jan",
    "Liesbeth",
    "Etienne",
    "Aline",
    "Guillaume",
    "Yvette",
    "Raoul",
    "Jeanne",
    "Pierre",
    "Alix",
    "Gautier",
    "Blanche",
    "Henri",
    "Colette",
    "Laurent",
    "Adele",
    "Louis",
    "Marion",
    "Lorenzo",
    "Lucia",
    "Pietro",
    "Bianca",
    "Matteo",
    "Giovanna",
    "Domenico",
    "Rosa",
    "Francesco",
    "Elena",
    "Tommaso",
    "Chiara",
    "Marco",
    "Caterina",
    "Paolo",
    "Franca",
    "Ferrando",
    "Ines",
    "Rodrigo",
    "Leonor",
    "Diego",
    "Teresa",
    "Sancho",
    "Constanza",
];

fn next_name(state: &mut u32, residents: &[Citizen]) -> String {
    // A full pass always finds a free name with a population cap of 30.
    *state = state.wrapping_mul(747796405).wrapping_add(2891336453);
    let start = (*state >> 8) as usize % NAMES.len();
    for offset in 0..NAMES.len() {
        let candidate = NAMES[(start + offset) % NAMES.len()];
        if !residents
            .iter()
            .any(|p| p.name.eq_ignore_ascii_case(candidate))
        {
            return candidate.into();
        }
    }
    unreachable!("name pool must exceed resident cap")
}
const TOWNS: [&str; 5] = ["Earth", "Air", "Sky", "Fire", "Water"];
#[derive(Serialize, Deserialize, Clone, Debug)]
struct Citizen {
    name: String,
    town: usize,
    age: u32,
    goal: String,
    vow: String,
    bold: bool,
    custom: bool,
    money: i32,
    shops: i32,
    voice: i32,
    study: i32,
    faith: String,
    party: bool,
    ally: Vec<i32>,
    past: Vec<String>,
    queue: Vec<String>,
    reason: String,
    source: String,
    action: String,
    peer: usize,
    site: usize,
    side: i32,
    reply: String,
    line: String,
    result: String,
    tries: u32,
    failed: u32,
    ai: u32,
    missed: u32,
    gen: u32,
}
fn log(v: &mut Vec<String>, s: String, n: usize) {
    v.push(s);
    if v.len() > n {
        v.remove(0);
    }
}
impl Citizen {
    fn new(i: usize, town: usize) -> Self {
        let goal = GOALS[i % 5];
        Self {
            name: String::new(),
            town,
            age: 22 + (i * 7 % 26) as u32,
            goal: goal.into(),
            vow: match goal {
                "Wealth" => "Own the largest trading house, whatever it costs.",
                "Faith" => "Unite the valley under the River Light.",
                "Equality" => "Make sure no household goes hungry.",
                "Power" => "Win the council and control the river.",
                _ => "Bring water to every field.",
            }
            .into(),
            bold: i % 3 == 0,
            custom: false,
            money: 24 + (i as i32 * 17 % 28),
            shops: 0,
            voice: 1,
            study: 0,
            faith: if goal == "Faith" { "River Light" } else { "" }.into(),
            party: false,
            ally: vec![0; 30],
            past: vec![],
            queue: vec![],
            reason: String::new(),
            source: String::new(),
            action: String::new(),
            peer: i,
            site: 0,
            side: 1,
            reply: String::new(),
            line: String::new(),
            result: String::new(),
            tries: 0,
            failed: 0,
            ai: 0,
            missed: 0,
            gen: 0,
        }
    }
    fn plan(&mut self, r: u32, town: &Town, id: usize) {
        let (moves, why) = match self.goal.as_str() {
            "None" => ("Work", "Control"),
            "Wealth" if self.money >= 42 + self.shops * 12 && self.shops < 25 => {
                ("Invest Trade", "Turn cash into a permanent income.")
            }
            "Wealth" if self.tries > 0 && self.failed > self.tries / 4 && r % 2 == 0 => {
                ("Work Work", "Rebuild capital after too many refusals.")
            }
            "Wealth" if self.bold && r % 3 != 0 => (
                "Swindle Trade",
                "Risk a fine to get ahead of the other merchants.",
            ),
            "Wealth" => ("Trade Work", "Build enough capital for another stall."),
            "Faith" if self.bold && r % 3 == 0 => {
                ("Collect Preach", "Ask for offerings to extend our reach.")
            }
            "Faith" => (
                "Preach Preach Collect",
                "Find believers and fund the congregation.",
            ),
            "Equality" if self.money > 20 && r % 2 == 0 => (
                "Share Organise",
                "Build solidarity by giving away my savings.",
            ),
            "Equality" => ("Organise Work", "Win a majority for a public dividend."),
            "Power"
                if self.bold
                    && town.leader == id
                    && town.dam < 3
                    && self.town != 4
                    && town.water < 10 =>
            {
                (
                    "Dam Campaign",
                    "Secure the headwaters before asking for votes.",
                )
            }
            "Power" => (
                "Campaign Campaign Work",
                "Earn enough votes to control the council.",
            ),
            _ if town.canals >= 6 => (
                "Study Share Work",
                "Share the benefits of a completed irrigation network.",
            ),
            _ if self.study >= 2 => ("Irrigate Study", "Put my research to work in the fields."),
            _ => ("Study Work Study", "Test a better irrigation design."),
        };
        self.queue = moves.split_whitespace().map(str::to_owned).collect();
        self.reason = why.into();
        self.source = "Instinct".into();
    }
}
#[derive(Serialize, Deserialize, Debug, Clone)]
struct Town {
    name: String,
    water: i32,
    dam: i32,
    canals: i32,
    leader: usize,
    dividend: bool,
}
#[derive(Serialize, Deserialize, Debug, Clone)]
struct World {
    version: u32,
    #[serde(default)]
    naming_seed: u32,
    round: u32,
    seed: u32,
    people: Vec<Citizen>,
    towns: Vec<Town>,
    news: Vec<String>,
    crisis: String,
    grace: i32,
    meeting: bool,
    appointments: Vec<(usize, usize)>,
    answer: String,
}
impl World {
    fn new(seed: u32) -> Self {
        let mut w = Self {
            version: 2,
            naming_seed: seed ^ 0xb017dc39,
            round: 0,
            seed,
            people: Vec::with_capacity(30),
            towns: (0..5)
                .map(|i| Town {
                    name: TOWNS[i].into(),
                    water: 8,
                    dam: 0,
                    canals: 0,
                    leader: 4 * i + 3,
                    dividend: false,
                })
                .collect(),
            news: vec![],
            crisis: String::new(),
            grace: 3,
            meeting: false,
            appointments: vec![],
            answer: String::new(),
        };
        for i in 0..20 {
            let mut c = Citizen::new(i, i / 4);
            c.name = next_name(&mut w.naming_seed, &w.people);
            w.people.push(c);
        }
        w.schedule();
        w
    }
    fn roll(&mut self) -> u32 {
        self.seed = self.seed.wrapping_mul(1664525).wrapping_add(1013904223);
        self.seed >> 8
    }
    fn news(&mut self, s: String) {
        log(
            &mut self.news,
            format!("Day {}   {}", self.round / 3 + 1, s),
            36,
        )
    }
    fn schedule(&mut self) {
        self.meeting = false;
        for t in 0..5 {
            let mut ids: Vec<usize> = (0..self.people.len())
                .filter(|&i| self.people[i].town == t)
                .collect();
            for j in 0..ids.len() - 1 {
                let k = j + self.roll() as usize % (ids.len() - j);
                ids.swap(j, k);
            }
            // Player invitations come first. Remaining partners are drawn locally.
            let mut booked = vec![];
            for &(a, b) in &self.appointments {
                if ids.contains(&a) && ids.contains(&b) {
                    ids.retain(|&x| x != a && x != b);
                    booked.extend([a, b]);
                }
            }
            booked.append(&mut ids);
            let ids = booked;
            let mut sites = vec![];
            for pair in ids.chunks(2) {
                for &i in pair {
                    let r = self.roll();
                    let c = &mut self.people[i];
                    if c.queue.is_empty() {
                        c.plan(r, &self.towns[t], i);
                    }
                    c.action = c.queue.remove(0);
                    c.line = String::new();
                    c.result = String::new();
                }
                let mut site = match self.people[pair[0]].action.as_str() {
                    "Irrigate" | "Dam" => 0,
                    "Study" | "Preach" => 1,
                    "Trade" | "Invest" | "Swindle" => 2,
                    "Campaign" | "Organise" => 3,
                    _ => 4,
                };
                while sites.contains(&site) {
                    site = (site + 1) % 5;
                }
                sites.push(site);
                for (k, &i) in pair.iter().enumerate() {
                    let c = &mut self.people[i];
                    c.site = site;
                    c.side = if k == 0 { -1 } else { 1 };
                    c.peer = pair[(k + 1) % pair.len()];
                }
            }
        }
        self.appointments.clear();
    }
    fn act(&mut self, i: usize) {
        let r = self.roll() % 100;
        let j = self.people[i].peer;
        let mut a = self.people[i].clone();
        let b = &mut self.people[j];
        let town = &mut self.towns[a.town];
        let together = i != j;
        let mut trust = 0;
        let mut ok = true;
        a.tries += 1;
        let (speech, outcome) = match a.action.as_str() {
            "Swindle" if together => {
                if r < 55 && b.money > 5 {
                    let n = 12.min(b.money);
                    b.money -= n;
                    a.money += n;
                    trust = -3;
                    (
                        "This deed is worth twice the price.",
                        format!("Took {n} coins from {} with a false deed.", b.name),
                    )
                } else {
                    a.money = (a.money - 6).max(0);
                    ok = false;
                    trust = -2;
                    (
                        "Perhaps we can settle this quietly.",
                        format!("{} exposed the fraud. Fined up to 6 coins.", b.name),
                    )
                }
            }
            "Trade" if together && b.money >= 4 && b.ally[i] > -4 => {
                a.money += 6;
                b.money -= 4;
                b.study += 1;
                trust = 1;
                (
                    "Four coins for the plans?",
                    format!("Sold plans to {}. Earned 6 with market bonus.", b.name),
                )
            }
            "Invest" if a.money >= 42 + a.shops * 12 && a.shops < 25 => {
                a.money -= 42 + a.shops * 12;
                a.shops += 1;
                (
                    "A stall of my own!",
                    format!("Opened stall {}. Earns 5 per day.", a.shops),
                )
            }
            "Preach" if together && !a.faith.is_empty() => {
                if b.faith == a.faith {
                    trust = 1;
                    a.voice += 1;
                    (
                        "We keep the same faith.",
                        format!("Strengthened ties with {}.", b.name),
                    )
                } else if b.goal != "Faith" && r < if b.faith.is_empty() { 70 } else { 20 } {
                    b.faith = a.faith.clone();
                    trust = 2;
                    a.voice += 3;
                    (
                        "Will you walk with us?",
                        format!("{} joined {}.", b.name, a.faith),
                    )
                } else {
                    ok = false;
                    trust = -1;
                    ("Hear me out.", format!("{} rejected the teaching.", b.name))
                }
            }
            "Collect" if together && !a.faith.is_empty() && b.faith == a.faith && b.money >= 3 => {
                b.money -= 3;
                a.money += 3;
                a.voice += 2;
                (
                    "An offering for our order?",
                    format!("Received 3 coins from {}.", b.name),
                )
            }
            "Organise" if together => {
                a.party = true;
                b.party = true;
                trust = 1;
                (
                    "We deserve a share.",
                    format!("Rallied {} for a dividend vote.", b.name),
                )
            }
            "Share" if together && a.money >= 8 => {
                a.money -= 8;
                b.money += 8;
                trust = 3;
                (
                    "Take this, my friend.",
                    format!("Gave {} eight coins.", b.name),
                )
            }
            "Campaign" if together => {
                a.voice += if b.ally[i] >= 0 { 3 } else { 1 };
                trust = 1;
                (
                    "Can I count on you?",
                    format!("Courted {} for the council.", b.name),
                )
            }
            "Dam" if town.leader == i && town.dam < 3 && a.town < 4 => {
                town.dam += 1;
                (
                    "Hold back the river.",
                    "Diverted water from downstream villages.".into(),
                )
            }
            "Study" => {
                a.study += 1;
                (
                    "Look at the riverbed.",
                    "Mapped a channel. +1 insight.".into(),
                )
            }
            "Irrigate" if a.study >= 2 && town.canals < 6 => {
                a.study -= 2;
                town.canals += 1;
                (
                    "Open the sluice!",
                    "Built a canal. +1 water every dawn.".into(),
                )
            }
            "Work" => {
                let n = 2 + town.water / 2;
                a.money += n;
                (
                    "A day's honest work.",
                    format!("Earned {n} coins at the mill."),
                )
            }
            _ => {
                ok = false;
                (
                    "I'll need another way.",
                    format!("{} blocked by local conditions. Replanning.", a.action),
                )
            }
        };
        if together {
            a.ally[j] = (a.ally[j] + trust).clamp(-9, 9);
            b.ally[i] = (b.ally[i] + trust).clamp(-9, 9);
        }
        if !ok {
            a.failed += 1;
            a.queue.clear();
        }
        a.reply = match (a.action.as_str(), ok) {
            ("Swindle", false) => "This seal is a forgery!",
            ("Swindle", true) => "Wait, where is the seal?",
            ("Preach", true) => "Then let us walk together.",
            ("Preach", false) => "My beliefs are my own.",
            ("Collect", true) => "Three coins. Use them wisely.",
            ("Trade", true) => "Deal. I'll study them tonight.",
            ("Share", true) => "I won't forget this.",
            ("Campaign", true) if b.ally[i] < 0 => "After what you did?",
            ("Campaign", true) => "Tell me what you stand for.",
            ("Organise", true) => "I'll stand with you.",
            ("Dam", true) => "And the villages downstream?",
            ("Invest", true) => "Save me a place in line!",
            ("Irrigate", true) => "At last, water for the fields.",
            ("Study", true) => "Try the shallow bend.",
            (_, false) => "Perhaps another time.",
            _ => "See you at the mill.",
        }
        .into();
        if together && trust != 0 {
            log(
                &mut b.past,
                format!(
                    "D{}  {} tried {}. Trust {:+}.",
                    self.round / 3 + 1,
                    a.name,
                    a.action,
                    trust
                ),
                7,
            );
        }
        a.line = speech.into();
        a.result = outcome.clone();
        log(
            &mut a.past,
            format!("D{}  {}", self.round / 3 + 1, outcome),
            7,
        );
        self.people[i] = a;
    }
    fn dawn(&mut self) {
        let day = self.round / 3;
        self.grace = 6.min(self.grace + 1);
        let mut supply = if day % 6 >= 4 { 6 } else { 9 };
        for t in 0..5 {
            let ids: Vec<_> = (0..self.people.len())
                .filter(|&i| self.people[i].town == t)
                .collect();
            let town = &mut self.towns[t];
            town.water = (supply + town.dam + town.canals).clamp(0, 12);
            supply -= town.dam;
            if day % 12 == 0 {
                town.canals = (town.canals - 1).max(0);
                town.dam = (town.dam - 1).max(0);
            }
            let mut pot = 0;
            for &i in &ids {
                let c = &mut self.people[i];
                c.money = (c.money + c.shops * 5 + town.water - 9).max(0);
                if town.dividend {
                    let tax = (c.money / 10).min(10);
                    pot += tax;
                    c.money -= tax;
                }
            }
            for &i in &ids {
                self.people[i].money += pot / ids.len() as i32;
            }
            if day % 3 == 0 {
                town.leader = *ids
                    .iter()
                    .max_by_key(|&&i| {
                        self.people[i].voice
                            + ids.iter().map(|&j| self.people[j].ally[i]).sum::<i32>()
                    })
                    .unwrap();
                town.dividend =
                    ids.iter().filter(|&&i| self.people[i].party).count() * 2 > ids.len();
                let msg = format!(
                    "{} elected {}. Dividend {}.",
                    town.name,
                    self.people[town.leader].name,
                    if town.dividend { "passed" } else { "rejected" }
                );
                self.news(msg);
            }
        }
        if day % 12 == 0 {
            for i in 0..self.people.len() {
                let r = self.roll();
                let c = &mut self.people[i];
                c.age += 1;
                if c.age >= 68 && (r % 8 == 0 || c.age >= 85) {
                    let mut heir = Citizen::new((r % 20) as usize, c.town);
                    heir.gen = c.gen + 1;
                    // Pick after copying the estate so the prior name stays reserved.
                    heir.age = 18;
                    heir.faith = c.faith.clone();
                    heir.money = c.money / 2;
                    heir.shops = c.shops / 2;
                    let previous = c.name.clone();
                    let age = c.age;
                    heir.name = next_name(&mut self.naming_seed, &self.people);
                    let s = format!(
                        "{} died aged {}. {} inherited half the estate.",
                        previous, age, heir.name
                    );
                    self.people[i] = heir;
                    for p in &mut self.people {
                        p.ally[i] = 0;
                    }
                    self.news(s);
                }
            }
        }
        if day % 9 == 4 {
            let richest = self
                .people
                .iter()
                .enumerate()
                .max_by_key(|(_, p)| p.money)
                .unwrap();
            self.crisis=format!("{} holds {} coins. Families demand a levy of half this fortune for the poorest resident. Will you back them or let the merchant expand?",richest.1.name,richest.1.money);
        } else if day % 9 == 7 {
            let priest = self.people.iter().find(|p| !p.faith.is_empty());
            if let Some(p) = priest {
                self.crisis=format!("{} seeks council recognition for {}. A charter would bring funding and influence. Will you grant it or support the opposition?",p.name,p.faith);
            }
        } else if day % 9 == 1 {
            self.crisis="The millers want to divert the river to Earth. Water village asks you to open every dam. Whose harvest will you protect?".into();
        }
    }
    fn step(&mut self) {
        if self.meeting {
            self.round += 1;
            if self.round % 3 == 0 {
                self.dawn();
            }
            self.schedule();
        } else {
            for i in 0..self.people.len() {
                self.act(i);
            }
            self.meeting = true;
        }
    }
    fn command(&mut self, v: Value) -> Result<(), String> {
        self.answer.clear();
        let get = |k: &str| v[k].as_str().unwrap_or("");
        let i = v["id"].as_u64().unwrap_or(0) as usize;
        if i >= self.people.len() {
            return Err("Unknown resident".into());
        }
        let c = &mut self.people[i];
        match get("cmd") {
            "load" => {
                let mut w: World =
                    serde_json::from_value(v["world"].clone()).map_err(|_| "Unreadable world")?;
                if !(1..=2).contains(&w.version)
                    || !(20..=30).contains(&w.people.len())
                    || w.towns.len() != 5
                    || w.people.iter().any(|p| {
                        p.town >= 5 || p.peer >= w.people.len() || p.site >= 5 || p.ally.len() != 30
                    })
                    || w.towns.iter().any(|t| t.leader >= w.people.len())
                {
                    return Err("Invalid world".into());
                }
                if w.version == 1 {
                    // Never search/replace player prose. Archived memories keep the
                    // names recorded when those events took place.
                    w.naming_seed = w.seed ^ 0xb017dc39;
                    for i in 0..w.people.len() {
                        if !w.people[i].custom {
                            w.people[i].name = next_name(&mut w.naming_seed, &w.people);
                        }
                    }
                    w.version = 2;
                }
                *self = w;
            }
            "step" => self.step(),
            "new" => *self = World::new(v["seed"].as_u64().unwrap_or(17) as u32),
            "read" => (),
            "create" => {
                let t = c.town;
                if self.people.iter().filter(|p| p.town == t).count() >= 6 {
                    return Err("Village full. Try another village.".into());
                }
                let mut p = Citizen::new(self.people.len(), t);
                if !GOALS.contains(&get("goal")) || get("name").trim().is_empty() {
                    return Err("Choose a name and ambition.".into());
                }
                p.goal = get("goal").into();
                p.vow = get("vow").chars().take(260).collect();
                p.name = get("name").trim().chars().take(22).collect();
                p.faith = get("faith").trim().chars().take(26).collect();
                if p.goal == "Faith" && p.faith.is_empty() {
                    p.faith = "River Light".into();
                }
                p.bold = v["bold"] == true;
                p.custom = true;
                p.age = 21;
                p.peer = self.people.len();
                p.site = 4;
                p.action = "Work".into();
                p.source = "Arrival".into();
                p.reason = "Settling in. My first plan starts next round.".into();
                self.news(format!(
                    "{} arrived in {} to pursue {}.",
                    p.name, TOWNS[t], p.goal
                ));
                self.people.push(p);
            }
            "plan" | "suggest" => {
                let q = v["moves"].as_array().ok_or("No plan")?;
                if q.is_empty()
                    || q.len() > 4
                    || q.iter().any(|x| !MOVES.contains(&x.as_str().unwrap_or("")))
                {
                    return Err("Plan rejected. Unknown action or length.".into());
                }
                c.queue = q.iter().map(|x| x.as_str().unwrap().to_owned()).collect();
                c.reason = get("why").chars().take(160).collect();
                if get("cmd") == "plan" {
                    c.ai += 1;
                    c.source = "Local AI".into();
                } else {
                    c.source = "Your advice".into();
                }
                self.answer = format!("{} plans to {}.", c.name, c.queue.join(" → "));
            }
            "invite" => {
                let j = v["other"].as_u64().ok_or("Choose a neighbour")? as usize;
                if j == i || j >= self.people.len() || self.people[j].town != self.people[i].town {
                    return Err("Choose a neighbour".into());
                }
                self.appointments
                    .retain(|&(a, b)| ![a, b].contains(&i) && ![a, b].contains(&j));
                self.appointments.push((i, j));
                self.answer = format!(
                    "{} will meet {} next round.",
                    self.people[i].name, self.people[j].name
                );
            }
            "miss" => c.missed += 1,
            "gift" if self.grace >= 1 => {
                self.grace -= 1;
                c.money += 20;
                self.answer = format!("{} received 20 coins.", c.name);
                log(&mut c.past, self.answer.clone(), 7);
            }
            "river" if !self.crisis.is_empty() => {
                let line = match get("choice") {
                    "Levy" => {
                        let rich = self
                            .people
                            .iter()
                            .enumerate()
                            .max_by_key(|(_, p)| p.money)
                            .unwrap()
                            .0;
                        let poor = self
                            .people
                            .iter()
                            .enumerate()
                            .min_by_key(|(_, p)| p.money)
                            .unwrap()
                            .0;
                        let n = self.people[rich].money / 2;
                        self.people[rich].money -= n;
                        self.people[poor].money += n;
                        self.people[poor].party = true;
                        "You redistributed half the fortune. The recipient joined the movement."
                    }
                    "Expand" => {
                        self.people
                            .iter_mut()
                            .max_by_key(|p| p.money)
                            .unwrap()
                            .shops += 1;
                        "You granted a new stall to the wealthiest resident."
                    }
                    "Charter" => {
                        if let Some(p) = self.people.iter_mut().find(|p| !p.faith.is_empty()) {
                            p.voice += 15;
                            p.money += 30;
                        }
                        "The council granted a charter and 30 coins."
                    }
                    "Oppose" => {
                        for p in &mut self.people {
                            if p.faith.is_empty() {
                                p.voice += 6;
                            }
                        }
                        "Independent voices gained influence."
                    }
                    "Open" => {
                        for t in &mut self.towns {
                            t.dam = 0;
                        }
                        "You opened the gates. Water returns at dawn."
                    }
                    "Divert" => {
                        self.towns[0].dam = 3;
                        "You granted Earth the water rights. Downstream farms lose water at dawn."
                    }
                    _ => "You left the decision to the councils.",
                };
                self.crisis.clear();
                self.news(line.into());
                self.answer = line.into();
            }
            _ => return Err("Action unavailable".into()),
        }
        Ok(())
    }
}
fn main() {
    if std::env::args().any(|x| x == "--experiment") {
        experiment();
        return;
    }
    let mut w = World::new(42);
    for line in io::stdin().lock().lines().map_while(Result::ok) {
        if line == "quit" {
            break;
        }
        let result = serde_json::from_str(&line)
            .map_err(|e| e.to_string())
            .and_then(|v| w.command(v));
        if let Err(e) = result {
            println!("{}", json!({"error":e}));
        } else {
            println!("{}", serde_json::to_string(&w).unwrap());
        }
    }
}
fn experiment() {
    println!("seed,goal,attempts,failed,peak_cash,followers,canals,dam,dividend");
    for seed in 1..=10 {
        for goal in [
            "Control",
            "Wealth",
            "Faith",
            "Equality",
            "Power",
            "Discovery",
        ] {
            let mut w = World::new(seed);
            w.people[0].goal = "None".into();
            w.people[0].queue.clear();
            if goal == "Control" {
                w.people[0].goal = "None".into();
            }
            if goal != "Control" {
                w.people[0].goal = goal.into();
                w.people[0].faith = if goal == "Faith" {
                    "New order".into()
                } else {
                    "".into()
                };
                w.people[0].queue.clear();
                w.people[0].reason.clear();
            }
            w.schedule();
            let mut peak = 0;
            let mut attempts = 0;
            let mut blocked = 0;
            for _ in 0..3600 {
                w.step();
                if w.people[0].gen == 0 {
                    peak = peak.max(w.people[0].money);
                    attempts = w.people[0].tries;
                    blocked = w.people[0].failed;
                }
                if !w.crisis.is_empty() {
                    w.crisis.clear();
                }
            }
            let t = &w.towns[0];
            println!(
                "{seed},{goal},{},{},{peak},{},{},{},{}",
                attempts,
                blocked,
                w.people.iter().filter(|p| p.faith == "New order").count(),
                t.canals,
                t.dam,
                t.dividend
            );
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn persistence() {
        let mut w = World::new(2);
        w.command(json!({"cmd":"create","name":"A","goal":"Wealth","bold":true}))
            .unwrap();
        for _ in 0..1000 {
            w.step();
        }
        let c = &w.people[20];
        assert_eq!(c.goal, "Wealth");
        assert_eq!(c.tries, 500);
        let mut copy = World::new(3);
        copy.command(json!({"cmd":"load","world":w})).unwrap();
        w.step();
        copy.step();
        assert_eq!(format!("{w:?}"), format!("{copy:?}"));
    }
    #[test]
    fn plan() {
        let mut w = World::new(1);
        assert!(w.command(json!({"cmd":"plan","moves":["Mint"]})).is_err());
        w.command(json!({"cmd":"plan","moves":["Work"],"why":"capital"}))
            .unwrap();
        w.step();
        w.step();
        assert_eq!(w.people[0].action, "Work");
        assert_eq!(w.people[0].source, "Local AI");
    }
    #[test]
    fn invited_pair() {
        let mut w = World::new(42);
        w.command(json!({"cmd":"invite","id":0,"other":3})).unwrap();
        w.step();
        w.step();
        assert_eq!(w.people[0].peer, 3);
        assert_eq!(w.people[3].peer, 0);
        assert!(w.appointments.is_empty());
    }
    #[test]
    fn names_survive_succession_and_old_saves() {
        let mut w = World::new(42);
        let same = World::new(42);
        let other = World::new(43);
        assert_eq!(w.people[0].name, same.people[0].name);
        assert_ne!(w.people[0].name, other.people[0].name);
        assert_eq!(w.seed, same.seed);
        w.command(json!({"cmd":"create","goal":"Wealth","name":"My choice"}))
            .unwrap();
        w.version = 1;
        w.people[0].name = "Old occupant".into();
        w.command(json!({"cmd":"load","world":w})).unwrap();
        assert_eq!(w.people[20].name, "My choice");
        assert_eq!(w.version, 2);
        let before = w.people[0].name.clone();
        assert_ne!(before, "Old occupant");
        w.command(json!({"cmd":"load","world":w})).unwrap();
        assert_eq!(w.people[0].name, before);
        for c in &mut w.people {
            c.age = 84;
        }
        w.round = 36;
        w.dawn();
        assert_ne!(w.people[0].name, before);
        let mut seen = std::collections::HashSet::new();
        for c in &w.people {
            assert!(NAMES.contains(&c.name.as_str()));
            assert!(seen.insert(c.name.clone()));
        }
    }
    #[test]
    fn endurance() {
        let mut w = World::new(15);
        for _ in 0..600000 {
            w.step();
        }
        assert!(serde_json::to_vec(&w).unwrap().len() < 100000);
    }
}
