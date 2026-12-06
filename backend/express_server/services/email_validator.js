import dns from "node:dns/promises";

const EMAIL_SYNTAX = /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$/i;

const RESERVED_TLDS = new Set([
  "arpa",
  "example",
  "home",
  "internal",
  "invalid",
  "lan",
  "local",
  "localhost",
  "onion",
  "test",
]);

const RESERVED_DOMAINS = new Set([
  "example.com",
  "example.net",
  "example.org",
  "fake.com",
  "localhost",
  "test.com",
  "test.net",
  "test.org",
]);

// Known major working mailbox providers bypass live DNS MX lookup latency
// while still passing strict syntax validation.
const TRUSTED_PROVIDER_DOMAINS = new Set([
  "aol.com",
  "fastmail.com",
  "gmail.com",
  "gmx.com",
  "gmx.net",
  "googlemail.com",
  "hey.com",
  "hotmail.co.uk",
  "hotmail.com",
  "icloud.com",
  "live.com",
  "mac.com",
  "me.com",
  "msn.com",
  "outlook.com",
  "outlook.in",
  "pm.me",
  "proton.me",
  "protonmail.com",
  "rediffmail.com",
  "yahoo.co.in",
  "yahoo.co.uk",
  "yahoo.com",
  "yandex.com",
  "zoho.com",
  "zohomail.com",
  "zohomail.in",
]);

// Comprehensive disposable / temporary / burner email domain blocklist,
// including rotating temp-mail.org, 1secmail, guerrilla, mailinator, yopmail,
// 10minutemail, mohmal, mail.tm, tmailor, and related services.
const DISPOSABLE_DOMAINS = new Set([
  "0-mail.com",
  "10mail.org",
  "10minemail.com",
  "10minutemail.co.uk",
  "10minutemail.com",
  "10minutemail.de",
  "10minutemail.net",
  "10minutemail.org",
  "1secmail.com",
  "1secmail.net",
  "1secmail.org",
  "20minutemail.com",
  "20minutemail.it",
  "33mail.com",
  "aluminico.com",
  "anonaddy.com",
  "anonaddy.me",
  "any.pink",
  "armyspy.com",
  "bankours.com",
  "binkmail.com",
  "bobmail.info",
  "boun.cr",
  "bouncr.com",
  "btcmod.com",
  "burnermail.io",
  "chammy.info",
  "chitthi.in",
  "cndps.com",
  "cool.fr.nf",
  "courriel.fr.nf",
  "crazymailing.com",
  "cuvox.de",
  "cyclelove.cc",
  "dayrep.com",
  "dcctb.com",
  "dcodesign.com",
  "deadaddress.com",
  "devnullmail.com",
  "discard.email",
  "discardmail.com",
  "discardmail.de",
  "disposableaddress.com",
  "disposableemailaddresses.com",
  "dispostable.com",
  "dodgeit.com",
  "dodgit.com",
  "donemail.ru",
  "dontreg.com",
  "dropmail.me",
  "e4ward.com",
  "edny.net",
  "einrot.com",
  "email60.com",
  "emailfake.com",
  "emailigo.de",
  "emailinfive.com",
  "emailmiser.com",
  "emailondeck.com",
  "emailtemporario.com.br",
  "emailwarden.com",
  "epaiy.com",
  "esiix.com",
  "ethereal.email",
  "fakeinbox.com",
  "fakemail.fr",
  "fakemail.net",
  "fakemailgenerator.com",
  "fex.plus",
  "fexbox.org",
  "fexpost.com",
  "filzmail.com",
  "fleckens.hu",
  "generator.email",
  "get2mail.fr",
  "getairmail.com",
  "getnada.com",
  "getonemail.com",
  "ghosttexter.de",
  "grr.la",
  "guerrillamail.biz",
  "guerrillamail.co",
  "guerrillamail.com",
  "guerrillamail.de",
  "guerrillamail.info",
  "guerrillamail.net",
  "guerrillamail.org",
  "guerrillamailblock.com",
  "gufum.com",
  "gustr.com",
  "harakirimail.com",
  "hide.biz.st",
  "hmamail.com",
  "hulapla.de",
  "imails.info",
  "inboxbear.com",
  "inboxkitten.com",
  "incognitomail.com",
  "incognitomail.net",
  "incognitomail.org",
  "indigobook.com",
  "inpwa.com",
  "instant-mail.de",
  "intopwa.com",
  "jetable.com",
  "jetable.fr.nf",
  "jetable.net",
  "jetable.org",
  "jourrapide.com",
  "kasmail.com",
  "kbox.li",
  "klzlk.com",
  "koszmail.pl",
  "kurzepost.de",
  "laafd.com",
  "letthemeatspam.com",
  "lhsdv.com",
  "lifebyfood.com",
  "lookugly.com",
  "lortemail.dk",
  "lr78.com",
  "m4ilweb.info",
  "maboard.com",
  "mail-temporaire.fr",
  "mail.gw",
  "mail.tm",
  "mailbidon.com",
  "mailblocks.com",
  "mailbucket.org",
  "mailcatch.com",
  "maildrop.cc",
  "maileater.com",
  "mailexpire.com",
  "mailfreeonline.com",
  "mailimate.com",
  "mailin8r.com",
  "mailinater.com",
  "mailinator.com",
  "mailinator.net",
  "mailinator.org",
  "mailinator2.com",
  "mailme.ir",
  "mailme.lv",
  "mailmetrash.com",
  "mailmoat.com",
  "mailnator.com",
  "mailnesia.com",
  "mailnull.com",
  "mailscrap.com",
  "mailshell.com",
  "mailsiphon.com",
  "mailslite.com",
  "mailtemp.info",
  "mailto.plus",
  "mailtothis.com",
  "mailtrap.io",
  "mailzilla.com",
  "makemetheking.com",
  "mbx.cc",
  "mechanicspedia.com",
  "mega.zik.dj",
  "meinspamschutz.de",
  "meltmail.com",
  "merepost.com",
  "messagebeamer.de",
  "mierdamail.com",
  "mintemail.com",
  "minutemail.com",
  "moakt.cc",
  "moakt.com",
  "moakt.ws",
  "mohmal.com",
  "mohmal.im",
  "mohmal.in",
  "mohmal.tech",
  "moncourrier.fr.nf",
  "monemail.fr.nf",
  "monmail.fr.nf",
  "mrotzis.com",
  "mt2009.com",
  "mt2014.com",
  "mt2015.com",
  "mx0.wwwnew.eu",
  "mycleaninbox.net",
  "mymail.infos.st",
  "mypartyclip.de",
  "myphantomemail.com",
  "mytemp.email",
  "mytrashmail.com",
  "nada.email",
  "nada.ltd",
  "neomailbox.com",
  "nepwk.com",
  "nervmich.net",
  "nervtmich.net",
  "netmails.com",
  "netmails.net",
  "netzidiot.de",
  "neverbox.com",
  "no-spam.ws",
  "nobulk.com",
  "noclickemail.com",
  "nogmailspam.info",
  "nomail.xl.cx",
  "nomail2me.com",
  "nomorespamemails.com",
  "nospam.ze.tc",
  "nospam4.us",
  "nospamfor.us",
  "nospamthanks.info",
  "notmailinator.com",
  "nowmymail.com",
  "nurfuerspam.de",
  "objectmail.com",
  "obobbo.com",
  "oneoffemail.com",
  "onewaymail.com",
  "oopi.org",
  "ordinaryamerican.net",
  "otherinbox.com",
  "ourklips.com",
  "outlawspam.com",
  "ovpn.to",
  "owlpic.com",
  "pancakemail.com",
  "pjjkp.com",
  "plexolan.de",
  "pokemail.net",
  "pookmail.com",
  "proxymail.eu",
  "prtnx.com",
  "psoxs.com",
  "putthisinyourspamdatabase.com",
  "quickinbox.com",
  "rcpt.at",
  "reallymymail.com",
  "recode.me",
  "reconmail.com",
  "recursor.net",
  "regbypass.com",
  "rhyta.com",
  "rmqkr.net",
  "rover.info",
  "rppkn.com",
  "rtrtr.com",
  "s0ny.net",
  "safetymail.info",
  "saynotospams.com",
  "selfdestructingmail.com",
  "sendspamhere.com",
  "sharklasers.com",
  "shiftmail.com",
  "shortmail.net",
  "sibmail.com",
  "simplelogin.com",
  "simplelogin.fr",
  "simplelogin.io",
  "skeefmail.com",
  "slaskpost.se",
  "slopsbox.com",
  "smellfear.com",
  "snakemail.com",
  "sneakemail.com",
  "snkmail.com",
  "sofimail.com",
  "sofort-mail.de",
  "sogetthis.com",
  "solarnyx.com",
  "soodonims.com",
  "spam.la",
  "spam.su",
  "spam4.me",
  "spamavert.com",
  "spambelt.com",
  "spambog.com",
  "spambog.de",
  "spambog.ru",
  "spambox.us",
  "spamcannon.com",
  "spamcannon.net",
  "spamcon.org",
  "spamcorptastic.com",
  "spamcowboy.com",
  "spamcowboy.net",
  "spamcowboy.org",
  "spamday.com",
  "spamex.com",
  "spamfree.eu",
  "spamfree24.org",
  "spamgourmet.com",
  "spamgourmet.net",
  "spamgourmet.org",
  "spamherelots.com",
  "spamhereplease.com",
  "spamhole.com",
  "spamify.com",
  "spaminator.de",
  "spamkill.info",
  "spaml.com",
  "spaml.de",
  "spammotel.com",
  "spamobox.com",
  "spamoff.de",
  "spamslicer.com",
  "spamspot.com",
  "spamthis.co.uk",
  "spamthisplease.com",
  "spamtrail.com",
  "speed.1s.fr",
  "supergreatmail.com",
  "supermailer.jp",
  "superrito.com",
  "suremail.info",
  "teewars.org",
  "teleworm.com",
  "teleworm.us",
  "temp-mail.io",
  "temp-mail.org",
  "temp-mail.ru",
  "tempail.com",
  "tempalias.com",
  "tempe-mail.com",
  "tempemail.biz",
  "tempemail.co.za",
  "tempemail.com",
  "tempemail.net",
  "tempinbox.co.uk",
  "tempinbox.com",
  "tempmail.com",
  "tempmail.de",
  "tempmail.email",
  "tempmail.net",
  "tempmail.org",
  "tempmail.plus",
  "tempmailaddress.com",
  "tempmaildemo.com",
  "tempmailer.com",
  "tempmailer.de",
  "tempmailo.com",
  "tempomail.fr",
  "temporarily.de",
  "temporarioemail.com.br",
  "temporaryemail.net",
  "temporaryemail.us",
  "temporaryforwarding.com",
  "temporaryinbox.com",
  "temporarymailaddress.com",
  "tempr.email",
  "tempsky.com",
  "thanksnospam.info",
  "thankyou2010.com",
  "thc.st",
  "thelimestones.com",
  "thisisnotmyrealemail.com",
  "thismail.net",
  "throwaway.email",
  "throwawayemailaddress.com",
  "throwawaymail.com",
  "tilien.com",
  "tittbit.in",
  "tmail.gg",
  "tmail.ws",
  "tmailinator.com",
  "tmailor.com",
  "tmmbt.net",
  "tmmcv.com",
  "tmmcv.net",
  "tmmwj.com",
  "tmmwj.net",
  "tmpmail.net",
  "tmpmail.org",
  "tofeat.com",
  "toiea.com",
  "tradermail.info",
  "trash-amil.com",
  "trash-mail.at",
  "trash-mail.com",
  "trash-mail.de",
  "trash2009.com",
  "trash2010.com",
  "trash2011.com",
  "trashdevil.com",
  "trashdevil.de",
  "trashemail.de",
  "trashmail.com",
  "trashmail.io",
  "trashmail.me",
  "trashmail.net",
  "trashmail.org",
  "trashymail.com",
  "trashymail.net",
  "trbvm.com",
  "trialmail.de",
  "trillianpro.com",
  "turual.com",
  "twinmail.de",
  "txcct.com",
  "tyldd.com",
  "uggsrock.com",
  "umail.net",
  "upliftnow.com",
  "uplipht.com",
  "vddaz.com",
  "venompen.com",
  "veryrealemail.com",
  "viditag.com",
  "viewcastmedia.com",
  "viewcastmedia.net",
  "viewcastmedia.org",
  "webm4il.info",
  "wegwerfadresse.de",
  "wegwerfemail.com",
  "wegwerfemail.de",
  "wegwerfmail.de",
  "wegwerfmail.net",
  "wegwerfmail.org",
  "wetrainbayarea.com",
  "wetrainbayarea.org",
  "wh4f.org",
  "whyspam.me",
  "willhackforfood.biz",
  "willselfdestruct.com",
  "winemaven.info",
  "wireconnected.com",
  "wronghead.com",
  "wuuvo.com",
  "wuzup.net",
  "wuzupmail.net",
  "wwjmp.com",
  "wwwnew.eu",
  "xagloo.com",
  "xemaps.com",
  "xents.com",
  "xmaily.com",
  "xojxe.com",
  "xoxy.net",
  "yep.it",
  "yogamaven.com",
  "yoggm.com",
  "yopmail.com",
  "yopmail.fr",
  "yopmail.net",
  "zehnminuten.de",
  "zehnminutenmail.de",
  "zippymail.info",
  "zoaxe.com",
  "zoemail.org",
]);

// Known disposable MX receiver host substrings (catches rotating domains
// pointing to shared temporary mailbox infrastructure).
const DISPOSABLE_MX_HOST_PATTERNS = [
  "temp-mail",
  "tempmail",
  "tmpmail",
  "tmailor",
  "10minutemail",
  "guerrillamail",
  "sharklasers",
  "mailinator",
  "yopmail",
  "maildrop.cc",
  "dispostable",
  "trashmail",
  "1secmail",
  "mohmal",
  "mail.tm",
  "mail.gw",
  "fakeinbox",
  "emailfake",
  "generator.email",
  "getnada",
  "inboxkitten",
  "mailnesia",
  "burnermail",
  "dropmail",
  "harakirimail",
  "moakt",
  "throwaway",
  "fex.plus",
  "mailto.plus",
  "mailtrap",
  "ethereal.email",
  "simplelogin",
  "anonaddy",
];

// Known disposable mail-collector MX IPs (e.g., 159.203.157.224 is shared by
// rotating temp-mail.org domains like aluminico.com, bankours.com, dcodesign.com, epaiy.com).
const DISPOSABLE_MX_IPS = new Set([
  "159.203.157.224",
]);

const DNS_CACHE_TTL_MS = 10 * 60 * 1000;
const DNS_TIMEOUT_MS = 4000;
const dnsVerificationCache = new Map();

export const TEMP_EMAIL_ERROR =
  "Temporary or disposable email addresses are not allowed. Please use a valid working email address.";
export const INVALID_EMAIL_ERROR = "Enter a valid working email address.";
export const UNDELIVERABLE_EMAIL_ERROR =
  "This email domain does not appear to accept mail. Please enter a valid working email address.";

export function normalizeEmail(value) {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}

function getEnvBlockedDomains() {
  const raw = process.env.BLOCKED_EMAIL_DOMAINS || "";
  if (!raw.trim()) return [];
  return raw
    .split(",")
    .map((item) => item.trim().toLowerCase())
    .filter(Boolean);
}

function getEnvBlockedMxIps() {
  const raw = process.env.BLOCKED_EMAIL_MX_IPS || "";
  if (!raw.trim()) return [];
  return raw
    .split(",")
    .map((item) => item.trim())
    .filter(Boolean);
}

function matchesDomainSet(domain, domainSet) {
  if (domainSet.has(domain)) return true;
  const labels = domain.split(".");
  for (let i = 1; i < labels.length - 1; i += 1) {
    if (domainSet.has(labels.slice(i).join("."))) return true;
  }
  return false;
}

function isPrivateOrBogusIpv4(ip) {
  const parts = ip.split(".").map(Number);
  if (parts.length !== 4 || parts.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) {
    return false;
  }
  const [a, b] = parts;
  if (a === 0 || a === 10 || a === 127) return true;
  if (a === 169 && b === 254) return true;
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a === 100 && b >= 64 && b <= 127) return true;
  if (a >= 224) return true;
  return false;
}

/**
 * Synchronous check for syntax, RFC reserved/test domains, and known
 * disposable/temporary email providers.
 */
export function checkEmailSync(email) {
  const clean = normalizeEmail(email);
  if (!clean || clean.length > 254 || !EMAIL_SYNTAX.test(clean)) {
    return { ok: false, reason: "invalid_syntax", error: INVALID_EMAIL_ERROR };
  }
  const atIndex = clean.lastIndexOf("@");
  const local = clean.slice(0, atIndex);
  const domain = clean.slice(atIndex + 1);
  if (!local || local.length > 64 || local.startsWith(".") || local.endsWith(".") || local.includes("..")) {
    return { ok: false, reason: "invalid_syntax", error: INVALID_EMAIL_ERROR };
  }
  const labels = domain.split(".");
  const tld = labels[labels.length - 1] || "";
  if (tld.length < 2 || /^\d+$/.test(tld)) {
    return { ok: false, reason: "invalid_syntax", error: INVALID_EMAIL_ERROR };
  }
  if (RESERVED_TLDS.has(tld) || matchesDomainSet(domain, RESERVED_DOMAINS)) {
    return { ok: false, reason: "reserved_domain", error: TEMP_EMAIL_ERROR };
  }
  if (matchesDomainSet(domain, DISPOSABLE_DOMAINS)) {
    return { ok: false, reason: "disposable_domain", error: TEMP_EMAIL_ERROR };
  }
  const extraBlocked = getEnvBlockedDomains();
  if (extraBlocked.length > 0 && matchesDomainSet(domain, new Set(extraBlocked))) {
    return { ok: false, reason: "blocked_domain", error: TEMP_EMAIL_ERROR };
  }
  return { ok: true, email: clean, domain };
}

function withTimeout(promise, ms) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => {
      const err = new Error("DNS_TIMEOUT");
      err.code = "ETIMEOUT";
      reject(err);
    }, ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

async function verifyDomainMx(domain, resolver) {
  if (TRUSTED_PROVIDER_DOMAINS.has(domain)) {
    return { ok: true };
  }
  const useCache = !resolver;
  if (useCache) {
    const cached = dnsVerificationCache.get(domain);
    if (cached && cached.expiresAt > Date.now()) {
      return cached.result;
    }
  }

  const resolveMx = resolver?.resolveMx ?? ((host) => withTimeout(dns.resolveMx(host), DNS_TIMEOUT_MS));
  const resolve4 = resolver?.resolve4 ?? ((host) => withTimeout(dns.resolve4(host), DNS_TIMEOUT_MS));

  let result;
  try {
    const records = await resolveMx(domain);
    const exchanges = (Array.isArray(records) ? records : [])
      .map((rec) => String(rec?.exchange || "").trim().toLowerCase().replace(/\.$/, ""))
      .filter(Boolean);

    if (exchanges.length === 0) {
      result = { ok: false, reason: "no_mx_records", error: UNDELIVERABLE_EMAIL_ERROR };
    } else {
      const disposableHost = exchanges.find(
        (host) =>
          matchesDomainSet(host, DISPOSABLE_DOMAINS) ||
          DISPOSABLE_MX_HOST_PATTERNS.some((pattern) => host.includes(pattern)),
      );
      if (disposableHost) {
        result = { ok: false, reason: "disposable_mx_host", error: TEMP_EMAIL_ERROR };
      } else {
        const blockedIps = new Set([...DISPOSABLE_MX_IPS, ...getEnvBlockedMxIps()]);
        let checkedIps = [];
        for (const host of exchanges.slice(0, 3)) {
          try {
            const ips = await resolve4(host);
            if (Array.isArray(ips)) checkedIps.push(...ips);
          } catch {
            // Some MX hosts may be IPv6-only or temporarily unreachable via A lookup.
          }
        }
        if (checkedIps.some((ip) => blockedIps.has(ip))) {
          result = { ok: false, reason: "disposable_mx_ip", error: TEMP_EMAIL_ERROR };
        } else if (checkedIps.length > 0 && checkedIps.every((ip) => isPrivateOrBogusIpv4(ip))) {
          result = { ok: false, reason: "private_mx_ip", error: UNDELIVERABLE_EMAIL_ERROR };
        } else {
          result = { ok: true };
        }
      }
    }
  } catch (err) {
    const code = err?.code || "";
    if (["ENOTFOUND", "ENODATA", "EBADNAME", "EREFUSED", "ESERVFAIL", "ETIMEOUT", "EAI_AGAIN"].includes(code)) {
      result = { ok: false, reason: "dns_lookup_failed", error: UNDELIVERABLE_EMAIL_ERROR };
    } else {
      result = { ok: false, reason: "dns_lookup_failed", error: UNDELIVERABLE_EMAIL_ERROR };
    }
  }

  if (useCache) {
    if (dnsVerificationCache.size > 1000) dnsVerificationCache.clear();
    dnsVerificationCache.set(domain, {
      result,
      expiresAt: Date.now() + DNS_CACHE_TTL_MS,
    });
  }
  return result;
}

/**
 * Full async validation ensuring an email is syntactically valid, is NOT a
 * temporary/disposable/burner email (by domain, MX host, or MX IP), and belongs
 * to a working mail-receiving domain.
 */
export async function validateWorkingEmail(email, options = {}) {
  const syncResult = checkEmailSync(email);
  if (!syncResult.ok) return syncResult;
  const mxResult = await verifyDomainMx(syncResult.domain, options.resolver);
  if (!mxResult.ok) return mxResult;
  return { ok: true, email: syncResult.email, domain: syncResult.domain };
}

/**
 * Parses a nodemailer `to` field (string, comma-separated list, or array) and
 * filters to strictly verified working email addresses.
 */
export async function filterWorkingRecipients(toValue, options = {}) {
  const rawList = Array.isArray(toValue)
    ? toValue.flatMap((entry) => String(entry || "").split(","))
    : String(toValue || "").split(",");

  const unique = [
    ...new Set(
      rawList
        .map((entry) => {
          const match = String(entry || "").match(/<([^>]+)>/);
          return normalizeEmail(match ? match[1] : entry);
        })
        .filter(Boolean),
    ),
  ];

  const valid = [];
  const blocked = [];
  for (const addr of unique) {
    const verdict = await validateWorkingEmail(addr, options);
    if (verdict.ok) {
      valid.push(verdict.email);
    } else {
      blocked.push({ email: addr, reason: verdict.reason, error: verdict.error });
    }
  }
  return { valid, blocked };
}

export function clearEmailValidatorCache() {
  dnsVerificationCache.clear();
}
