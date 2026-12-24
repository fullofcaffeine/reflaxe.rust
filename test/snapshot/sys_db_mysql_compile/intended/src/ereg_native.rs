//! Matcher behind Haxe's `EReg`.
//!
//! Why: Haxe regular expressions use Perl syntax with lookaround and backreferences, which Rust's
//! standard library does not have.
//! What: a parser for that syntax and a backtracking matcher. Positions are byte offsets into the text.
//! How: a pattern becomes a list of instructions. One explicit stack holds the alternatives still to try
//! and the group positions to restore, so long texts cannot overflow the thread stack. A match that
//! goes back more than `BACKTRACK_LIMIT` times is given up, as in PCRE.
use std::cell::RefCell;
use std::collections::HashMap;

const NONE: usize = usize::MAX;
const BACKTRACK_LIMIT: usize = 10_000_000;
const PROGRAM_LIMIT: usize = 100_000;
const NESTING_LIMIT: usize = 200;
const CACHE_LIMIT: usize = 64;
const LONE_QUANTIFIER: &str = "quantifier does not follow a repeatable item";

#[derive(Clone, Copy, Debug, PartialEq)]
enum Class {
    Digit,
    Word,
    Space,
    Horizontal,
    Vertical,
    Alpha,
    Alnum,
    Lower,
    Upper,
    Punct,
    Print,
    Graph,
    Control,
    Hex,
    Ascii,
    Number,
}

/// The zero of each block of ten decimal digits after ASCII (Unicode category Nd).
const ZEROS: [u32; 75] = [
    0x660, 0x6f0, 0x7c0, 0x966, 0x9e6, 0xa66, 0xae6, 0xb66, 0xbe6, 0xc66, 0xce6, 0xd66, 0xde6,
    0xe50, 0xed0, 0xf20, 0x1040, 0x1090, 0x17e0, 0x1810, 0x1946, 0x19d0, 0x1a80, 0x1a90, 0x1b50,
    0x1bb0, 0x1c40, 0x1c50, 0xa620, 0xa8d0, 0xa900, 0xa9d0, 0xa9f0, 0xaa50, 0xabf0, 0xff10,
    0x104a0, 0x10d30, 0x10d40, 0x11066, 0x110f0, 0x11136, 0x111d0, 0x112f0, 0x11450, 0x114d0,
    0x11650, 0x116c0, 0x116d0, 0x116da, 0x11730, 0x118e0, 0x11950, 0x11bf0, 0x11c50, 0x11d50,
    0x11da0, 0x11f50, 0x16130, 0x16a60, 0x16ac0, 0x16b50, 0x16d70, 0x1ccf0, 0x1d7ce, 0x1d7d8,
    0x1d7e2, 0x1d7ec, 0x1d7f6, 0x1e140, 0x1e2f0, 0x1e4f0, 0x1e5f1, 0x1e950, 0x1fbf0,
];

impl Class {
    fn holds(self, c: char) -> bool {
        match self {
            Class::Digit => {
                let code = u32::from(c);
                let block = ZEROS.partition_point(|zero| *zero <= code);
                c.is_ascii_digit() || block > 0 && code - ZEROS[block - 1] < 10
            }
            Class::Word => c.is_alphanumeric() || c == '_',
            Class::Space => c.is_whitespace() || c == '\u{180e}',
            Class::Horizontal => matches!(
                c,
                '\t' | ' ' | '\u{a0}' | '\u{1680}' | '\u{180e}' | '\u{2000}'
                    ..='\u{200a}' | '\u{202f}' | '\u{205f}' | '\u{3000}'
            ),
            Class::Vertical => matches!(c, '\n'..='\r' | '\u{85}' | '\u{2028}' | '\u{2029}'),
            Class::Alpha => c.is_alphabetic() && !c.is_numeric(),
            Class::Alnum => c.is_alphanumeric(),
            Class::Lower => c.is_lowercase() && !c.is_numeric(),
            Class::Upper => c.is_uppercase() && !c.is_numeric(),
            Class::Punct => c.is_ascii_punctuation(),
            Class::Print => c.is_ascii_graphic() || c == ' ',
            Class::Graph => c.is_ascii_graphic(),
            Class::Control => c.is_ascii_control(),
            Class::Hex => c.is_ascii_hexdigit(),
            Class::Ascii => c.is_ascii(),
            Class::Number => c.is_numeric(),
        }
    }
}

#[derive(Clone, Copy, Debug)]
enum Item {
    Range(char, char),
    Class(Class, bool),
}

/// A character class. `ascii` answers for the first 128 characters without reading `items`.
#[derive(Clone, Debug)]
struct Set {
    items: Vec<Item>,
    negated: bool,
    fold: bool,
    ascii: u128,
}

impl Set {
    fn new(items: Vec<Item>, negated: bool, fold: bool) -> Set {
        let mut set = Set {
            items,
            negated,
            fold,
            ascii: 0,
        };
        for code in 0..128u8 {
            if set.scan(char::from(code)) {
                set.ascii |= 1 << code;
            }
        }
        set
    }

    fn scan(&self, c: char) -> bool {
        let listed = |c: char| {
            self.items.iter().any(|item| match *item {
                Item::Range(low, high) => low <= c && c <= high,
                Item::Class(class, negated) => class.holds(c) != negated,
            })
        };
        (listed(c) || self.fold && [lower(c), upper(c), fold(c)].into_iter().any(listed))
            != self.negated
    }

    fn holds(&self, c: char) -> bool {
        if c.is_ascii() {
            self.ascii >> (c as u32) & 1 == 1
        } else {
            self.scan(c)
        }
    }
}

/// A test of one character.
#[derive(Clone, Debug)]
enum One {
    Char(char),
    /// Any case of a letter, held as `fold` gives it.
    Fold(char),
    Any,
    NotNewline,
    Set(Set),
}

impl One {
    fn holds(&self, c: char) -> bool {
        match self {
            One::Char(expected) => c == *expected,
            One::Fold(expected) => fold(c) == *expected,
            One::Any => true,
            One::NotNewline => c != '\n',
            One::Set(set) => set.holds(c),
        }
    }
}

fn lower(c: char) -> char {
    let mut mapped = c.to_lowercase();
    match (mapped.next(), mapped.next()) {
        (Some(one), None) => one,
        _ => c,
    }
}

fn upper(c: char) -> char {
    let mut mapped = c.to_uppercase();
    match (mapped.next(), mapped.next()) {
        (Some(one), None) => one,
        _ => c,
    }
}

/// One character for all cases of a letter: `s` for `S` and `\u{17f}`.
fn fold(c: char) -> char {
    if c.is_ascii() {
        c.to_ascii_lowercase()
    } else if c == 'ı' {
        // Its upper case is `I`, but only Turkish text treats the two as one letter.
        c
    } else {
        lower(upper(c))
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum Mode {
    Greedy,
    Lazy,
    Possessive,
}

#[derive(Clone, Copy, Debug)]
enum Place {
    TextStart,
    TextEnd,
    /// The end, or before a newline that ends the text.
    LastLineEnd,
    LineStart,
    LineEnd,
    Word,
    NotWord,
    /// Where the search began.
    SearchStart,
}

#[derive(Clone, Debug)]
enum Node {
    One(One),
    Cat(Vec<Node>),
    Alt(Vec<Node>),
    Group(Box<Node>, usize),
    Repeat(Box<Node>, usize, usize, Mode),
    Place(Place),
    Back(usize, bool),
    Look {
        body: Box<Node>,
        ahead: bool,
        negated: bool,
    },
    Atomic(Box<Node>),
    /// `\K`: the match starts here.
    Keep,
}

/// Which letters and rules the pattern letters `i`, `m`, `s` and `x` select.
#[derive(Clone, Copy, Debug, Default)]
struct Options {
    fold: bool,
    lines: bool,
    dot_all: bool,
    spaced: bool,
}

struct Parser<'a> {
    source: &'a [char],
    at: usize,
    options: Options,
    groups: usize,
    names: HashMap<String, usize>,
    /// The highest group number that a backreference uses, and where.
    highest_back: (usize, usize),
    depth: usize,
}

type Parsed<T> = Result<T, String>;

impl Parser<'_> {
    fn fail<T>(&self, message: &str) -> Parsed<T> {
        Err(format!(
            "Invalid regular expression at {}: {}",
            self.at, message
        ))
    }

    fn peek(&self) -> Option<char> {
        self.source.get(self.at).copied()
    }

    fn eat(&mut self, text: &str) -> bool {
        let matches = text
            .chars()
            .enumerate()
            .all(|(i, c)| self.source.get(self.at + i) == Some(&c));
        if matches {
            self.at += text.chars().count();
        }
        matches
    }

    fn until(&mut self, end: char) -> Parsed<String> {
        let mut text = String::new();
        while let Some(c) = self.peek() {
            self.at += 1;
            if c == end {
                return Ok(text);
            }
            text.push(c);
        }
        self.fail(&format!("missing {end}"))
    }

    /// Alternatives up to `)` or the end. Option letters set inside apply up to the same place.
    fn alternatives(&mut self) -> Parsed<Node> {
        self.depth += 1;
        if self.depth > NESTING_LIMIT {
            return self.fail("too many nested groups");
        }
        let outer = self.options;
        let mut branches = vec![self.sequence()?];
        while self.eat("|") {
            branches.push(self.sequence()?);
        }
        self.options = outer;
        self.depth -= 1;
        Ok(if branches.len() == 1 {
            branches.remove(0)
        } else {
            Node::Alt(branches)
        })
    }

    /// Moves past the white space and comments that the letter `x` allows, and says whether there were any.
    fn skip_spaces(&mut self) -> bool {
        let start = self.at;
        while self.options.spaced {
            match self.peek() {
                Some(c) if c.is_ascii_whitespace() => self.at += 1,
                Some('#') => {
                    while self.peek().is_some_and(|c| c != '\n') {
                        self.at += 1;
                    }
                }
                _ => break,
            }
        }
        self.at > start
    }

    fn sequence(&mut self) -> Parsed<Node> {
        let mut nodes = Vec::new();
        while let Some(c) = self.peek() {
            if c == '|' || c == ')' {
                break;
            }
            if self.skip_spaces() {
                continue;
            }
            if self.eat("\\Q") {
                let mut literals = Vec::new();
                while self.at < self.source.len() && !self.eat("\\E") {
                    literals.push(self.source[self.at]);
                    self.at += 1;
                }
                let last = literals.pop();
                nodes.extend(literals.into_iter().map(|c| self.literal(c)));
                if let Some(last) = last {
                    let node = self.literal(last);
                    nodes.push(self.repeated(node)?);
                }
                continue;
            }
            if self.eat("\\E") {
                continue;
            }
            if let Some(node) = self.atom()? {
                nodes.push(self.repeated(node)?);
            }
        }
        Ok(if nodes.len() == 1 {
            nodes.remove(0)
        } else {
            Node::Cat(nodes)
        })
    }

    fn literal(&self, c: char) -> Node {
        Node::One(if self.options.fold && c.is_alphabetic() {
            One::Fold(fold(c))
        } else {
            One::Char(c)
        })
    }

    fn class(&self, class: Class, negated: bool) -> Node {
        Node::One(One::Set(Set::new(
            vec![Item::Class(class, negated)],
            false,
            false,
        )))
    }

    /// Reads `{n}`, `{n,}` or `{n,m}`. Any other text after `{` is literal, as in Perl.
    fn counts(&mut self) -> Parsed<Option<(usize, usize)>> {
        let start = self.at;
        self.at += 1;
        let low = self.number();
        let counts = match low {
            Some(low) if self.eat("}") => Some((low, low)),
            Some(low) if self.eat(",") => match self.number() {
                Some(high) if self.eat("}") => Some((low, high)),
                None if self.eat("}") => Some((low, NONE)),
                _ => None,
            },
            _ => None,
        };
        match counts {
            None => self.at = start,
            Some((low, high)) => {
                if low > 65_535 || high != NONE && high > 65_535 {
                    return self.fail("number too big in {} quantifier");
                }
                if high < low {
                    return self.fail("numbers out of order in {} quantifier");
                }
            }
        }
        Ok(counts)
    }

    fn number(&mut self) -> Option<usize> {
        let mut value = None;
        while let Some(digit) = self.peek().and_then(|c| c.to_digit(10)) {
            value = Some((value.unwrap_or(0usize) * 10 + digit as usize).min(1_000_000));
            self.at += 1;
        }
        value
    }

    /// One quantifier after an item. A second one, or one after a place such as `^`, is an error.
    fn repeated(&mut self, node: Node) -> Parsed<Node> {
        let Some((low, high)) = self.quantifier()? else {
            return Ok(node);
        };
        if matches!(node, Node::Place(_) | Node::Keep) {
            return self.fail(LONE_QUANTIFIER);
        }
        self.skip_spaces();
        let mode = if self.eat("?") {
            Mode::Lazy
        } else if self.eat("+") {
            Mode::Possessive
        } else {
            Mode::Greedy
        };
        if self.quantifier()?.is_some() {
            return self.fail(LONE_QUANTIFIER);
        }
        Ok(Node::Repeat(Box::new(node), low, high, mode))
    }

    fn quantifier(&mut self) -> Parsed<Option<(usize, usize)>> {
        self.skip_spaces();
        let counts = match self.peek() {
            Some('*') => (0, NONE),
            Some('+') => (1, NONE),
            Some('?') => (0, 1),
            Some('{') => return self.counts(),
            _ => return Ok(None),
        };
        self.at += 1;
        Ok(Some(counts))
    }

    fn atom(&mut self) -> Parsed<Option<Node>> {
        let c = self.source[self.at];
        self.at += 1;
        Ok(Some(match c {
            '.' if self.options.dot_all => Node::One(One::Any),
            '.' => Node::One(One::NotNewline),
            '^' if self.options.lines => Node::Place(Place::LineStart),
            '^' => Node::Place(Place::TextStart),
            '$' if self.options.lines => Node::Place(Place::LineEnd),
            '$' => Node::Place(Place::LastLineEnd),
            '[' => self.set()?,
            '(' => return self.group(),
            '\\' => self.escape()?,
            '*' | '+' | '?' => {
                self.at -= 1;
                return self.fail(LONE_QUANTIFIER);
            }
            _ => self.literal(c),
        }))
    }

    fn group(&mut self) -> Parsed<Option<Node>> {
        if !self.eat("?") {
            return self.captured(None).map(Some);
        }
        if self.eat("#") {
            self.until(')')?;
            return Ok(None);
        }
        for (prefix, ahead, negated) in [
            ("=", true, false),
            ("!", true, true),
            ("<=", false, false),
            ("<!", false, true),
        ] {
            if self.eat(prefix) {
                let body = Box::new(self.closed()?);
                return Ok(Some(Node::Look {
                    body,
                    ahead,
                    negated,
                }));
            }
        }
        if self.eat(":") {
            return self.closed().map(Some);
        }
        if self.eat(">") {
            return Ok(Some(Node::Atomic(Box::new(self.closed()?))));
        }
        if self.eat("P=") {
            let name = self.until(')')?;
            return self.named_back(&name).map(Some);
        }
        if self.eat("P<") || self.eat("<") {
            let name = self.until('>')?;
            return self.captured(Some(name)).map(Some);
        }
        if self.eat("'") {
            let name = self.until('\'')?;
            return self.captured(Some(name)).map(Some);
        }
        let mut options = self.options;
        let mut on = true;
        while let Some(c) = self.peek() {
            self.at += 1;
            match c {
                '-' => on = false,
                'i' => options.fold = on,
                'm' => options.lines = on,
                's' => options.dot_all = on,
                'x' => options.spaced = on,
                ')' => {
                    self.options = options;
                    return Ok(None);
                }
                ':' => {
                    let outer = self.options;
                    self.options = options;
                    let node = self.closed()?;
                    self.options = outer;
                    return Ok(Some(node));
                }
                _ => {
                    self.at -= 1;
                    break;
                }
            }
        }
        self.fail("this kind of group is not supported")
    }

    /// The rest of a group. The group without a capture keeps its extent, so `(?:a|b)c` works.
    fn closed(&mut self) -> Parsed<Node> {
        let node = self.alternatives()?;
        if !self.eat(")") {
            return self.fail("missing closing parenthesis");
        }
        Ok(node)
    }

    fn captured(&mut self, name: Option<String>) -> Parsed<Node> {
        self.groups += 1;
        let index = self.groups;
        if let Some(name) = name {
            if name.is_empty() || self.names.insert(name, index).is_some() {
                return self.fail("group name is empty or used twice");
            }
        }
        Ok(Node::Group(Box::new(self.closed()?), index))
    }

    fn back(&mut self, index: usize) -> Node {
        if index > self.highest_back.0 {
            self.highest_back = (index, self.at);
        }
        Node::Back(index, self.options.fold)
    }

    fn named_back(&mut self, name: &str) -> Parsed<Node> {
        match self.names.get(name).copied() {
            Some(index) => Ok(self.back(index)),
            None => self.fail("reference to non-existent subpattern"),
        }
    }

    /// `\d` and the like: a class that is also valid inside `[...]`.
    fn escaped_class(&mut self, c: char) -> Parsed<Option<(Class, bool)>> {
        Ok(Some(match c {
            'd' => (Class::Digit, false),
            'D' => (Class::Digit, true),
            'w' => (Class::Word, false),
            'W' => (Class::Word, true),
            's' => (Class::Space, false),
            'S' => (Class::Space, true),
            'h' => (Class::Horizontal, false),
            'H' => (Class::Horizontal, true),
            'v' => (Class::Vertical, false),
            'V' => (Class::Vertical, true),
            'p' | 'P' => {
                let name = if self.eat("{") {
                    self.until('}')?
                } else {
                    let one = self.peek().map(String::from).unwrap_or_default();
                    self.at += 1;
                    one
                };
                let (name, inverted) = match name.strip_prefix('^') {
                    Some(rest) => (rest, true),
                    None => (name.as_str(), false),
                };
                let class = match name {
                    "L" => Class::Alpha,
                    "Lu" => Class::Upper,
                    "Ll" => Class::Lower,
                    "N" => Class::Number,
                    _ => return self.fail("this Unicode property is not supported"),
                };
                (class, inverted != (c == 'P'))
            }
            _ => return Ok(None),
        }))
    }

    /// An escape for one character, or `None` when `c` is not one.
    fn escaped_char(&mut self, c: char) -> Parsed<Option<char>> {
        let code = match c {
            'n' => 10,
            'r' => 13,
            't' => 9,
            'f' => 12,
            'e' => 27,
            'a' => 7,
            'x' => {
                let digits = if self.eat("{") {
                    self.until('}')?
                } else {
                    self.hex_digits(2)
                };
                if digits.is_empty() {
                    0
                } else {
                    u32::from_str_radix(&digits, 16).unwrap_or(u32::MAX)
                }
            }
            'u' => u32::from_str_radix(&self.hex_digits(4), 16).unwrap_or(u32::MAX),
            'c' => {
                let letter = self.peek().filter(char::is_ascii);
                self.at += 1;
                letter.map_or(u32::MAX, |c| u32::from(c.to_ascii_uppercase()) ^ 64)
            }
            '0' => {
                let mut value = 0;
                for _ in 0..2 {
                    if let Some(digit) = self.peek().and_then(|c| c.to_digit(8)) {
                        value = value * 8 + digit;
                        self.at += 1;
                    }
                }
                value
            }
            _ if !c.is_ascii_alphanumeric() => return Ok(Some(c)),
            _ => return Ok(None),
        };
        match char::from_u32(code) {
            Some(c) => Ok(Some(c)),
            None => self.fail("invalid character code"),
        }
    }

    fn hex_digits(&mut self, most: usize) -> String {
        let mut digits = String::new();
        while digits.len() < most {
            match self.peek() {
                Some(c) if c.is_ascii_hexdigit() => digits.push(c),
                _ => break,
            }
            self.at += 1;
        }
        digits
    }

    fn escape(&mut self) -> Parsed<Node> {
        let Some(c) = self.peek() else {
            return self.fail("\\ at end of pattern");
        };
        self.at += 1;
        if let Some((class, negated)) = self.escaped_class(c)? {
            return Ok(self.class(class, negated));
        }
        Ok(match c {
            'b' => Node::Place(Place::Word),
            'B' => Node::Place(Place::NotWord),
            'A' => Node::Place(Place::TextStart),
            'z' => Node::Place(Place::TextEnd),
            'Z' => Node::Place(Place::LastLineEnd),
            'G' => Node::Place(Place::SearchStart),
            'K' => Node::Keep,
            'N' => Node::One(One::NotNewline),
            'R' => Node::Atomic(Box::new(Node::Alt(vec![
                Node::Cat(vec![Node::One(One::Char('\r')), Node::One(One::Char('\n'))]),
                self.class(Class::Vertical, false),
            ]))),
            'k' => {
                let end = match self.peek() {
                    Some('<') => '>',
                    Some('{') => '}',
                    Some('\'') => '\'',
                    _ => return self.fail("\\k is not followed by a name"),
                };
                self.at += 1;
                let name = self.until(end)?;
                self.named_back(&name)?
            }
            'g' => {
                let braced = self.eat("{");
                let relative = self.eat("-");
                let number = self.number();
                let closed = !braced || self.eat("}");
                match number {
                    Some(n) if closed && relative && n >= 1 && n <= self.groups => {
                        self.back(self.groups + 1 - n)
                    }
                    Some(n) if closed && !relative && n >= 1 => self.back(n),
                    _ => return self.fail("\\g is not followed by a group number"),
                }
            }
            '1'..='9' => {
                self.at -= 1;
                let start = self.at;
                let number = self.number().unwrap_or(0);
                if number < 10 || number <= self.groups {
                    self.back(number)
                } else {
                    // Not a group: up to three octal digits.
                    self.at = start;
                    let mut value = 0;
                    let mut digits = 0;
                    while let (true, Some(digit)) =
                        (digits < 3, self.peek().and_then(|c| c.to_digit(8)))
                    {
                        value = value * 8 + digit;
                        digits += 1;
                        self.at += 1;
                    }
                    match char::from_u32(value) {
                        Some(c) if digits > 0 => self.literal(c),
                        _ => return self.fail("reference to non-existent subpattern"),
                    }
                }
            }
            _ => match self.escaped_char(c)? {
                Some(c) => self.literal(c),
                None => return self.fail("unrecognized character follows \\"),
            },
        })
    }

    fn set(&mut self) -> Parsed<Node> {
        let negated = self.eat("^");
        let mut items = Vec::new();
        let mut first = true;
        loop {
            let Some(c) = self.peek() else {
                return self.fail("missing terminating ] for character class");
            };
            if c == ']' && !first {
                self.at += 1;
                break;
            }
            first = false;
            if c == '[' && self.source.get(self.at + 1) == Some(&':') {
                if let Some(item) = self.posix()? {
                    items.push(item);
                    continue;
                }
            }
            let low = match self.set_member()? {
                Ok(c) => c,
                Err(item) => {
                    items.push(item);
                    continue;
                }
            };
            let ranged =
                self.peek() == Some('-') && self.source.get(self.at + 1).is_some_and(|c| *c != ']');
            if !ranged {
                items.push(Item::Range(low, low));
                continue;
            }
            self.at += 1;
            match self.set_member()? {
                Ok(high) if high < low => {
                    return self.fail("range out of order in character class")
                }
                Ok(high) => items.push(Item::Range(low, high)),
                Err(item) => {
                    items.extend([Item::Range(low, low), Item::Range('-', '-'), item]);
                }
            }
        }
        Ok(Node::One(One::Set(Set::new(
            items,
            negated,
            self.options.fold,
        ))))
    }

    /// One member of `[...]`: a character, or a class such as `\d`.
    fn set_member(&mut self) -> Parsed<Result<char, Item>> {
        let Some(c) = self.peek() else {
            return self.fail("missing terminating ] for character class");
        };
        self.at += 1;
        if c != '\\' {
            return Ok(Ok(c));
        }
        let Some(c) = self.peek() else {
            return self.fail("\\ at end of pattern");
        };
        self.at += 1;
        if let Some((class, negated)) = self.escaped_class(c)? {
            return Ok(Err(Item::Class(class, negated)));
        }
        if c == 'b' {
            return Ok(Ok('\u{8}'));
        }
        if let Some(mut value) = c.to_digit(8) {
            for _ in 0..2 {
                if let Some(digit) = self.peek().and_then(|c| c.to_digit(8)) {
                    value = value * 8 + digit;
                    self.at += 1;
                }
            }
            return Ok(Ok(char::from_u32(value).unwrap_or('\0')));
        }
        match self.escaped_char(c)? {
            Some(c) => Ok(Ok(c)),
            None => self.fail("unrecognized character follows \\"),
        }
    }

    /// `[:alpha:]` inside `[...]`, or `None` when the text is not such a name.
    fn posix(&mut self) -> Parsed<Option<Item>> {
        let rest: String = self.source[self.at + 2..].iter().take(12).collect();
        let Some(end) = rest.find(":]") else {
            return Ok(None);
        };
        let (name, negated) = match rest[..end].strip_prefix('^') {
            Some(name) => (name, true),
            None => (&rest[..end], false),
        };
        let class = match name {
            "alpha" => Class::Alpha,
            "digit" => Class::Digit,
            "alnum" => Class::Alnum,
            "lower" => Class::Lower,
            "upper" => Class::Upper,
            "space" => Class::Space,
            "blank" => Class::Horizontal,
            "punct" => Class::Punct,
            "print" => Class::Print,
            "graph" => Class::Graph,
            "cntrl" => Class::Control,
            "xdigit" => Class::Hex,
            "word" => Class::Word,
            "ascii" => Class::Ascii,
            _ if name.chars().all(|c| c.is_ascii_lowercase()) => {
                return self.fail("unknown POSIX class name");
            }
            _ => return Ok(None),
        };
        self.at += end + 4;
        Ok(Some(Item::Class(class, negated)))
    }
}

#[derive(Clone, Debug)]
enum Op {
    One(One),
    /// A repeated single character, without a stack entry for each repetition.
    Many(One, usize, usize, Mode),
    /// Continue at the first place, and at the second when that fails.
    Split(usize, usize),
    Jump(usize),
    Save(usize),
    /// Set the positions of a group: it started at the saved place and ends here.
    Group(usize, usize),
    /// Go back to the start of a loop when the last round consumed text since `Save`.
    Again(usize, usize),
    Place(Place),
    Back(usize, bool),
    /// The body follows and ends with `Done`; matching continues at `next`.
    Look {
        next: usize,
        negated: bool,
    },
    Atomic {
        next: usize,
    },
    /// Step back this many characters (lookbehind).
    Rewind(usize),
    Done,
}

struct Builder {
    code: Vec<Op>,
    /// Group positions, then one position for each loop.
    slots: usize,
}

impl Builder {
    fn push(&mut self, op: Op) -> Parsed<usize> {
        if self.code.len() >= PROGRAM_LIMIT {
            return Err("Invalid regular expression: it is too large".to_string());
        }
        self.code.push(op);
        Ok(self.code.len() - 1)
    }

    fn emit(&mut self, node: &Node) -> Parsed<()> {
        match node {
            Node::One(one) => {
                self.push(Op::One(one.clone()))?;
            }
            Node::Cat(nodes) => {
                for node in nodes {
                    self.emit(node)?;
                }
            }
            Node::Alt(branches) => {
                self.branches(branches, |builder, branch| builder.emit(branch))?
            }
            Node::Group(body, index) => {
                // The start is kept apart until the group ends, so a failed round keeps the old group.
                let start = self.slot();
                self.push(Op::Save(start))?;
                self.emit(body)?;
                self.push(Op::Group(start, *index))?;
            }
            Node::Repeat(body, low, high, mode) => self.repeat(body, *low, *high, *mode)?,
            Node::Place(place) => {
                self.push(Op::Place(*place))?;
            }
            Node::Back(index, fold) => {
                self.push(Op::Back(*index, *fold))?;
            }
            Node::Look {
                body,
                ahead,
                negated,
            } => {
                if holds_keep(body) {
                    return Err(
                        "Invalid regular expression: \\K is not allowed in lookarounds".to_string(),
                    );
                }
                let look = self.push(Op::Done)?;
                if *ahead {
                    self.emit(body)?;
                } else {
                    let branches = match &**body {
                        Node::Alt(branches) => branches.as_slice(),
                        one => std::slice::from_ref(one),
                    };
                    self.branches(branches, |builder, branch| {
                        let Some(width) = width(branch) else {
                            return Err("Invalid regular expression: lookbehind assertion is not fixed length".to_string());
                        };
                        if width > LONGEST_LOOKBEHIND {
                            return Err("Invalid regular expression: lookbehind assertion is too long".to_string());
                        }
                        builder.push(Op::Rewind(width))?;
                        builder.emit(branch)
                    })?;
                }
                self.push(Op::Done)?;
                self.code[look] = Op::Look {
                    next: self.code.len(),
                    negated: *negated,
                };
            }
            Node::Atomic(body) => self.atomic(|builder| builder.emit(body))?,
            Node::Keep => {
                self.push(Op::Save(0))?;
            }
        }
        Ok(())
    }

    fn slot(&mut self) -> usize {
        self.slots += 1;
        self.slots - 1
    }

    fn atomic(&mut self, body: impl FnOnce(&mut Builder) -> Parsed<()>) -> Parsed<()> {
        let start = self.push(Op::Done)?;
        body(self)?;
        self.push(Op::Done)?;
        self.code[start] = Op::Atomic {
            next: self.code.len(),
        };
        Ok(())
    }

    fn branches(
        &mut self,
        branches: &[Node],
        emit: impl Fn(&mut Builder, &Node) -> Parsed<()>,
    ) -> Parsed<()> {
        let mut ends = Vec::new();
        for (i, branch) in branches.iter().enumerate() {
            if i + 1 == branches.len() {
                emit(self, branch)?;
                break;
            }
            let split = self.push(Op::Done)?;
            emit(self, branch)?;
            ends.push(self.push(Op::Done)?);
            self.code[split] = Op::Split(split + 1, self.code.len());
        }
        for end in ends {
            self.code[end] = Op::Jump(self.code.len());
        }
        Ok(())
    }

    fn repeat(&mut self, body: &Node, low: usize, high: usize, mode: Mode) -> Parsed<()> {
        if let Node::One(one) = body {
            self.push(Op::Many(one.clone(), low, high, mode))?;
            return Ok(());
        }
        if mode == Mode::Possessive {
            return self.atomic(|builder| builder.repeat(body, low, high, Mode::Greedy));
        }
        for _ in 0..low {
            self.emit(body)?;
        }
        let split = |body: usize, next: usize| match mode {
            Mode::Lazy => Op::Split(next, body),
            _ => Op::Split(body, next),
        };
        if high == NONE {
            let round = self.slot();
            let start = self.push(Op::Done)?;
            self.push(Op::Save(round))?;
            self.emit(body)?;
            self.push(Op::Again(round, start))?;
            self.code[start] = split(start + 1, self.code.len());
        } else {
            let mut starts = Vec::new();
            for _ in low..high {
                starts.push(self.push(Op::Done)?);
                self.emit(body)?;
            }
            for start in starts {
                self.code[start] = split(start + 1, self.code.len());
            }
        }
        Ok(())
    }
}

/// The most characters that a lookbehind can go back, as in PCRE.
const LONGEST_LOOKBEHIND: usize = 65_535;

/// Whether `\K` is somewhere in a node.
fn holds_keep(node: &Node) -> bool {
    match node {
        Node::Keep => true,
        Node::Cat(nodes) | Node::Alt(nodes) => nodes.iter().any(holds_keep),
        Node::Group(body, _)
        | Node::Atomic(body)
        | Node::Repeat(body, ..)
        | Node::Look { body, .. } => holds_keep(body),
        Node::One(_) | Node::Place(_) | Node::Back(..) => false,
    }
}

/// The number of characters that a node matches, or `None` when it varies.
fn width(node: &Node) -> Option<usize> {
    match node {
        Node::One(_) => Some(1),
        Node::Cat(nodes) => nodes
            .iter()
            .try_fold(0usize, |sum, node| Some(sum.saturating_add(width(node)?))),
        Node::Alt(branches) => {
            let first = width(branches.first()?)?;
            branches
                .iter()
                .all(|branch| width(branch) == Some(first))
                .then_some(first)
        }
        Node::Group(body, _) | Node::Atomic(body) => width(body),
        Node::Repeat(body, low, high, _) if low == high => Some(width(body)?.saturating_mul(*low)),
        Node::Repeat(..) | Node::Back(..) => None,
        Node::Place(_) | Node::Look { .. } | Node::Keep => Some(0),
    }
}

/// A compiled pattern, or the message that says why it is not valid.
#[derive(Clone, Debug)]
pub struct Pattern {
    code: Vec<Op>,
    slots: usize,
    groups: usize,
    /// The match can start only at the first character of the text.
    anchored: bool,
    /// The only character that a match can start with, when there is one.
    first: Option<char>,
    problem: String,
}

impl Pattern {
    fn compile(source: &str, options: &str) -> Parsed<Pattern> {
        let mut letters = Options::default();
        for letter in options.chars() {
            match letter {
                'i' => letters.fold = true,
                'm' => letters.lines = true,
                's' => letters.dot_all = true,
                // Texts are always Unicode, and `EReg` itself handles `g`.
                'u' | 'g' => {}
                _ => return Err(format!("Unsupported regexp option '{letter}'")),
            }
        }
        let source: Vec<char> = source.chars().collect();
        let mut parser = Parser {
            source: &source,
            at: 0,
            options: letters,
            groups: 0,
            names: HashMap::new(),
            highest_back: (0, 0),
            depth: 0,
        };
        let node = parser.alternatives()?;
        if parser.at < source.len() {
            return parser.fail("unmatched closing parenthesis");
        }
        if parser.highest_back.0 > parser.groups {
            parser.at = parser.highest_back.1;
            return parser.fail("reference to non-existent subpattern");
        }
        let groups = parser.groups + 1;
        let mut builder = Builder {
            code: Vec::new(),
            slots: groups * 2,
        };
        builder.emit(&node)?;
        builder.push(Op::Done)?;
        let first = builder
            .code
            .iter()
            .find(|op| !matches!(op, Op::Save(slot) if *slot >= groups * 2));
        Ok(Pattern {
            anchored: matches!(first, Some(Op::Place(Place::TextStart))),
            first: match first {
                Some(Op::One(One::Char(c))) => Some(*c),
                Some(Op::Many(One::Char(c), low, _, _)) if *low > 0 => Some(*c),
                _ => None,
            },
            code: builder.code,
            slots: builder.slots,
            groups,
            problem: String::new(),
        })
    }
}

enum Entry {
    /// Continue here instead.
    Branch(usize, usize),
    /// Put a position back.
    Restore(usize, usize),
    /// Give back one character of a greedy repetition: (instruction, lowest end, current end).
    Shorter(usize, usize, usize),
    /// Take one more character in a lazy repetition: (instruction, current end, how many are left).
    Longer(usize, usize, usize),
}

struct Machine<'a> {
    code: &'a [Op],
    text: &'a str,
    search_start: usize,
    slots: Vec<usize>,
    stack: Vec<Entry>,
    backtracks: usize,
}

impl Machine<'_> {
    fn next(&self, at: usize) -> Option<char> {
        let byte = *self.text.as_bytes().get(at)?;
        if byte < 128 {
            Some(char::from(byte))
        } else {
            self.text[at..].chars().next()
        }
    }

    fn previous(&self, at: usize) -> Option<char> {
        self.text[..at].chars().next_back()
    }

    fn accepts(&self, one: &One, at: usize) -> Option<usize> {
        self.next(at)
            .filter(|c| one.holds(*c))
            .map(|c| at + c.len_utf8())
    }

    fn set(&mut self, slot: usize, value: usize) {
        self.stack.push(Entry::Restore(slot, self.slots[slot]));
        self.slots[slot] = value;
    }

    fn is_at(&self, place: Place, at: usize) -> bool {
        let end = self.text.len();
        match place {
            Place::TextStart => at == 0,
            Place::TextEnd => at == end,
            Place::LastLineEnd => at == end || at + 1 == end && self.text.ends_with('\n'),
            Place::LineStart => at == 0 || at < end && self.text.as_bytes()[at - 1] == b'\n',
            Place::LineEnd => at == end || self.text.as_bytes()[at] == b'\n',
            Place::SearchStart => at == self.search_start,
            Place::Word | Place::NotWord => {
                let word = |c: Option<char>| c.is_some_and(|c| Class::Word.holds(c));
                (word(self.previous(at)) != word(self.next(at))) == matches!(place, Place::Word)
            }
        }
    }

    /// The end of the text that a group matched, when that text also follows here.
    fn repeats(&self, group: usize, ignore_case: bool, at: usize) -> Option<usize> {
        let (start, end) = (self.slots[group * 2], self.slots[group * 2 + 1]);
        if start == NONE || end == NONE {
            return None;
        }
        let expected = &self.text[start..end];
        if !ignore_case {
            return self.text[at..]
                .starts_with(expected)
                .then_some(at + expected.len());
        }
        let mut at = at;
        for c in expected.chars() {
            let found = self.next(at)?;
            if fold(found) != fold(c) {
                return None;
            }
            at += found.len_utf8();
        }
        Some(at)
    }

    /// The first place to try, and the alternatives of a repeated character on the stack.
    fn many(&mut self, op: usize, at: usize) -> Option<usize> {
        let code = self.code;
        let Op::Many(one, low, high, mode) = &code[op] else {
            return None;
        };
        let mut at = at;
        for _ in 0..*low {
            at = self.accepts(one, at)?;
        }
        let left = if *high == NONE { NONE } else { high - low };
        if *mode == Mode::Lazy {
            if left > 0 {
                self.stack.push(Entry::Longer(op, at, left));
            }
            return Some(at);
        }
        let lowest = at;
        let mut taken = 0;
        while taken < left {
            match self.accepts(one, at) {
                Some(next) => at = next,
                None => break,
            }
            taken += 1;
        }
        if *mode == Mode::Greedy && at > lowest {
            self.stack.push(Entry::Shorter(op, lowest, at));
        }
        Some(at)
    }

    /// Goes back to the newest alternative above `base` on the stack.
    fn go_back(&mut self, base: usize) -> Option<(usize, usize)> {
        self.backtracks += 1;
        if self.backtracks > BACKTRACK_LIMIT {
            return None;
        }
        while self.stack.len() > base {
            match self.stack.pop()? {
                Entry::Branch(op, at) => return Some((op, at)),
                Entry::Restore(slot, value) => self.slots[slot] = value,
                Entry::Shorter(op, lowest, end) => {
                    let end = end - self.previous(end).map_or(1, char::len_utf8);
                    if end > lowest {
                        self.stack.push(Entry::Shorter(op, lowest, end));
                    }
                    return Some((op + 1, end));
                }
                Entry::Longer(op, end, left) => {
                    let code = self.code;
                    if let Op::Many(one, ..) = &code[op] {
                        if let Some(end) = self.accepts(one, end) {
                            let left = if left == NONE { NONE } else { left - 1 };
                            if left > 0 {
                                self.stack.push(Entry::Longer(op, end, left));
                            }
                            return Some((op + 1, end));
                        }
                    }
                }
            }
        }
        None
    }

    /// Runs from an instruction to its `Done`. Alternatives that are left stay on the stack.
    fn run(&mut self, op: usize, at: usize) -> Option<usize> {
        let base = self.stack.len();
        let code = self.code;
        let (mut op, mut at) = (op, at);
        loop {
            let next = match &code[op] {
                Op::Done => return Some(at),
                Op::One(one) => self.accepts(one, at).map(|at| (op + 1, at)),
                Op::Many(..) => self.many(op, at).map(|at| (op + 1, at)),
                Op::Split(first, second) => {
                    self.stack.push(Entry::Branch(*second, at));
                    Some((*first, at))
                }
                Op::Jump(target) => Some((*target, at)),
                Op::Save(slot) => {
                    self.set(*slot, at);
                    Some((op + 1, at))
                }
                Op::Group(start, group) => {
                    self.set(group * 2, self.slots[*start]);
                    self.set(group * 2 + 1, at);
                    Some((op + 1, at))
                }
                Op::Again(round, start) => {
                    let moved = self.slots[*round] != at;
                    Some((if moved { *start } else { op + 1 }, at))
                }
                Op::Place(place) => self.is_at(*place, at).then_some((op + 1, at)),
                Op::Back(group, fold) => self.repeats(*group, *fold, at).map(|at| (op + 1, at)),
                Op::Rewind(count) => {
                    let mut start = Some(at);
                    for _ in 0..*count {
                        start = start.and_then(|at| self.previous(at).map(|c| at - c.len_utf8()));
                    }
                    start.map(|at| (op + 1, at))
                }
                Op::Look { next, negated } => {
                    let inner = self.stack.len();
                    let found = self.run(op + 1, at).is_some();
                    if found && *negated {
                        self.undo(inner);
                    } else if found {
                        self.commit(inner);
                    }
                    (found != *negated).then_some((*next, at))
                }
                Op::Atomic { next } => {
                    let inner = self.stack.len();
                    let end = self.run(op + 1, at);
                    if end.is_some() {
                        self.commit(inner);
                    }
                    end.map(|end| (*next, end))
                }
            };
            (op, at) = match next {
                Some(next) => next,
                None => self.go_back(base)?,
            };
        }
    }

    /// Drops the alternatives above `base`. The group positions can still be put back.
    fn commit(&mut self, base: usize) {
        let mut kept = base;
        for i in base..self.stack.len() {
            if matches!(self.stack[i], Entry::Restore(..)) {
                self.stack.swap(kept, i);
                kept += 1;
            }
        }
        self.stack.truncate(kept);
    }

    fn undo(&mut self, base: usize) {
        while self.stack.len() > base {
            if let Some(Entry::Restore(slot, value)) = self.stack.pop() {
                self.slots[slot] = value;
            }
        }
    }
}

thread_local! {
    /// Compiled patterns, because Haxe creates a new `EReg` each time a literal such as `~/a+/` runs.
    static CACHE: RefCell<HashMap<(String, String), crate::HxRef<Pattern>>> = RefCell::new(HashMap::new());
}

/// The functions that `EReg` calls.
#[derive(Debug)]
pub struct ERegNative;

impl ERegNative {
    pub fn compile<S: AsRef<str>>(source: &S, options: &S) -> crate::HxRef<Pattern> {
        let key = (source.as_ref().to_string(), options.as_ref().to_string());
        if let Some(known) = CACHE.with(|cache| cache.borrow().get(&key).cloned()) {
            return known;
        }
        let pattern = Pattern::compile(&key.0, &key.1).unwrap_or_else(|problem| Pattern {
            code: vec![],
            slots: 0,
            groups: 0,
            anchored: false,
            first: None,
            problem,
        });
        let pattern = crate::HxRef::new(pattern);
        CACHE.with(|cache| {
            let mut cache = cache.borrow_mut();
            if cache.len() >= CACHE_LIMIT {
                cache.clear();
            }
            cache.insert(key, pattern.clone());
        });
        pattern
    }

    /// Why the pattern is not valid, or an empty text.
    pub fn problem(pattern: &crate::HxRef<Pattern>) -> String {
        pattern.borrow().problem.clone()
    }

    /// Searches `text[..end]` from `start`, both in bytes (-1: the whole text). Returns the start and end
    /// of the match and of each group (-1: not matched), nothing when there is no match, and one number
    /// when the pattern needs too many steps.
    pub fn find<S: AsRef<str>>(
        pattern: &crate::HxRef<Pattern>,
        text: &S,
        start: i32,
        end: i32,
    ) -> hxrt::array::Array<i32> {
        let pattern = pattern.borrow();
        let text = text.as_ref();
        let text = if end < 0 { text } else { &text[..end as usize] };
        let mut machine = Machine {
            code: &pattern.code,
            text,
            search_start: start as usize,
            slots: vec![NONE; pattern.slots],
            stack: Vec::new(),
            backtracks: 0,
        };
        let mut start = start as usize;
        loop {
            if let Some(first) = pattern.first {
                match text[start..].find(first) {
                    Some(offset) => start += offset,
                    None => break,
                }
            }
            machine.slots.fill(NONE);
            machine.slots[0] = start;
            machine.stack.clear();
            if let Some(end) = machine.run(0, start) {
                machine.slots[1] = end;
                let found = &machine.slots[..pattern.groups * 2];
                return hxrt::array::Array::from_vec(
                    found
                        .iter()
                        .map(|at| if *at == NONE { -1 } else { *at as i32 })
                        .collect(),
                );
            }
            if machine.backtracks > BACKTRACK_LIMIT {
                return hxrt::array::Array::from_vec(vec![-1]);
            }
            match machine.next(start) {
                Some(c) if !pattern.anchored => start += c.len_utf8(),
                _ => break,
            }
        }
        hxrt::array::Array::new()
    }

    pub fn slice<S: AsRef<str>>(text: &S, start: i32, end: i32) -> String {
        text.as_ref()[start as usize..end as usize].to_string()
    }

    pub fn byte_length<S: AsRef<str>>(text: &S) -> i32 {
        text.as_ref().len() as i32
    }

    /// The number of Haxe characters between two byte offsets.
    pub fn characters<S: AsRef<str>>(text: &S, start: i32, end: i32) -> i32 {
        text.as_ref()[start as usize..end as usize].chars().count() as i32
    }

    /// The byte offset `count` characters after `start`, or -1 beyond the end.
    pub fn after<S: AsRef<str>>(text: &S, start: i32, count: i32) -> i32 {
        let rest = &text.as_ref()[start as usize..];
        if count < 0 {
            return -1;
        }
        let offset = rest
            .char_indices()
            .map(|(offset, _)| offset)
            .chain([rest.len()])
            .nth(count as usize);
        offset.map_or(-1, |offset| start + offset as i32)
    }
}
