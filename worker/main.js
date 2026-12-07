const SESSION_DAYS = 30
const PBKDF2_ITERATIONS = 100000
const NAME_RE = /^[a-z0-9_]{3,20}$/
const LOGIN_TRIES = 10
const LOGIN_WINDOW = 15 * 60
const FORGOT_TRIES = 5
const FORGOT_WINDOW = 60 * 60
const RESET_MINUTES = 60

const UPLOADS_PER_DAY = 10
const MAX_CART_BYTES = 512 * 1024

const PAGE_SIZE = 24
const TABS = [
  ["featured", "Featured"],
  ["new", "New"],
  ["top", "Top rated"],
  ["played", "Most played"],
  ["wip", "Work in progress"]
]

const LICENCES = ["All rights reserved", "CC BY 4.0", "CC BY-SA 4.0", "CC BY-NC 4.0", "CC0", "MIT"]

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    const path = url.pathname
    const method = request.method

    if (method === "POST" && request.headers.get("Origin") !== url.origin) {
      return new Response("Bad origin", { status: 403 })
    }

    if (path === "/" && method === "GET") return homePage(request, env)

    if (path === "/register" && method === "GET") return registerPage(request, env)
    if (path === "/register" && method === "POST") return registerPost(request, env)
    if (path === "/login" && method === "GET") return loginPage(request, env)
    if (path === "/login" && method === "POST") return loginPost(request, env)
    if (path === "/logout" && method === "POST") return logoutPost(request, env)
    if (path === "/settings" && method === "GET") return settingsPage(request, env)
    if (path === "/settings/password" && method === "POST") return passwordPost(request, env)
    if (path === "/settings/delete" && method === "POST") return deletePost(request, env)
    if (path === "/forgot" && method === "GET") return forgotPage(request, env)
    if (path === "/forgot" && method === "POST") return forgotPost(request, env)
    if (path === "/reset" && method === "GET") return resetPage(request, env)
    if (path === "/reset" && method === "POST") return resetPost(request, env)

    if (path === "/upload" && method === "GET") return uploadPage(request, env)
    if (path === "/upload" && method === "POST") return uploadPost(request, env)

    const cartFile = path.match(/^\/c\/([a-z0-9-]+)\.r16\.png$/)
    if (cartFile && method === "GET") return cartFilePage(request, env, cartFile[1])
    const cartMatch = path.match(/^\/c\/([a-z0-9-]+)$/)
    if (cartMatch && method === "GET") return cartPage(request, env, cartMatch[1])

    const editMatch = path.match(/^\/c\/([a-z0-9-]+)\/edit$/)
    if (editMatch && method === "GET") return editPage(request, env, editMatch[1])
    if (editMatch && method === "POST") return editPost(request, env, editMatch[1])
    const deleteMatch = path.match(/^\/c\/([a-z0-9-]+)\/delete$/)
    if (deleteMatch && method === "POST") return deleteCartPost(request, env, deleteMatch[1])

    const playMatch = path.match(/^\/c\/([a-z0-9-]+)\/play$/)
    if (playMatch && method === "POST") return playPost(request, env, playMatch[1])


    if (path === "/auth/github" && method === "GET") return githubStart(request, env)
    if (path === "/auth/github/callback" && method === "GET") return githubCallback(request, env)

    return env.ASSETS.fetch(request)
  }
}

function now() {
  return Math.floor(Date.now() / 1000)
}

function escapeHtml(text) {
  return String(text)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;")
}

function toHex(bytes) {
  let out = ""
  for (const b of new Uint8Array(bytes)) {
    out += b.toString(16).padStart(2, "0")
  }
  return out
}

function fromHex(hex) {
  const out = new Uint8Array(hex.length / 2)
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.substr(i * 2, 2), 16)
  }
  return out
}

function randomHex(count) {
  const bytes = new Uint8Array(count)
  crypto.getRandomValues(bytes)
  return toHex(bytes)
}

async function sha256Hex(text) {
  const data = new TextEncoder().encode(text)
  return toHex(await crypto.subtle.digest("SHA-256", data))
}

async function hashPassword(password, saltHex) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"])
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: fromHex(saltHex), iterations: PBKDF2_ITERATIONS },
    key,
    256
  )
  return toHex(bits)
}

function sameText(a, b) {
  if (a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return diff === 0
}

async function checkPassword(row, password) {
  if (!row || row.pass_hash === null) return false
  const hash = await hashPassword(password, row.pass_salt)
  return sameText(hash, row.pass_hash)
}

async function passedBotCheck(request, env, form) {
  const body = new FormData()
  body.append("secret", env.TURNSTILE_SECRET)
  body.append("response", String(form.get("cf-turnstile-response") || ""))
  body.append("remoteip", request.headers.get("CF-Connecting-IP") || "")
  const response = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", { method: "POST", body: body })
  const result = await response.json()
  return result.success === true
}

async function triesKey(request, kind) {
  const ip = request.headers.get("CF-Connecting-IP") || "local"
  return kind + ":" + await sha256Hex(ip)
}

async function tooManyTries(env, key, limit) {
  const row = await env.DB.prepare("SELECT count, reset_at FROM tries WHERE key = ?").bind(key).first()
  if (!row) return false
  if (row.reset_at <= now()) return false
  return row.count >= limit
}

async function addTry(env, key, window) {
  const t = now()
  await env.DB.prepare(
    "INSERT INTO tries (key, count, reset_at) VALUES (?1, 1, ?2 + ?3) ON CONFLICT(key) DO UPDATE SET count = CASE WHEN reset_at <= ?2 THEN 1 ELSE count + 1 END, reset_at = CASE WHEN reset_at <= ?2 THEN ?2 + ?3 ELSE reset_at END"
  ).bind(key, t, window).run()
}

function readCookie(request, name) {
  const header = request.headers.get("Cookie") || ""
  for (const part of header.split(";")) {
    const eq = part.indexOf("=")
    if (eq < 0) continue
    if (part.slice(0, eq).trim() === name) return part.slice(eq + 1).trim()
  }
  return ""
}

async function currentUser(request, env) {
  const token = readCookie(request, "session")
  if (token === "") return null
  const tokenHash = await sha256Hex(token)
  return await env.DB.prepare(
    "SELECT users.id, users.name, users.email, users.role, users.github_id, users.pass_hash IS NOT NULL AS has_password FROM sessions JOIN users ON users.id = sessions.user_id WHERE sessions.token_hash = ? AND sessions.expires > ? AND users.banned = 0"
  ).bind(tokenHash, now()).first()
}

async function startSession(env, userId, to) {
  const token = randomHex(32)
  const tokenHash = await sha256Hex(token)
  const maxAge = SESSION_DAYS * 24 * 60 * 60
  await env.DB.prepare("INSERT INTO sessions (token_hash, user_id, expires) VALUES (?, ?, ?)")
    .bind(tokenHash, userId, now() + maxAge)
    .run()
  return new Response(null, {
    status: 303,
    headers: {
      "Location": to,
      "Set-Cookie": `session=${token}; Path=/; Max-Age=${maxAge}; HttpOnly; Secure; SameSite=Lax`
    }
  })
}

function redirect(to) {
  return new Response(null, { status: 303, headers: { "Location": to } })
}

function page(title, user, body, status = 200) {
  let account = `<a href="/login">Log in</a><a href="/register">Register</a>`
  if (user) {
    account = `<a href="/upload">Upload</a><a href="/settings">${escapeHtml(user.name)}</a>`
  }
  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)} - RICO-16</title>
<link rel="icon" href="/logo.png">
<link rel="stylesheet" href="/style.css">
</head>
<body>
<nav><div class="wrap">
<a class="brand" href="/">RICO-16</a>
<a href="/learn">Learn</a>
<a href="/cheatsheet">Cheatsheet</a>
<a href="/about">About</a>
${account}
</div></nav>
<main class="wrap">
${body}
</main>
</body>
</html>`
  return new Response(html, {
    status: status,
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Content-Security-Policy": "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self' https://challenges.cloudflare.com; frame-src 'self' https://challenges.cloudflare.com; connect-src 'self' https://challenges.cloudflare.com; frame-ancestors 'none'",
      "Cache-Control": "no-store"
    }
  })
}

function errorLine(error) {
  if (error === "") return ""
  return `<p class="error">${escapeHtml(error)}</p>`
}

function registerForm(env, name, email, error) {
  return `<h1>Register</h1>
${errorLine(error)}
<form class="form" method="post" action="/register">
<p><a class="btn alt" href="/auth/github">Register with GitHub</a></p>
<label>Name<input name="name" value="${escapeHtml(name)}" required minlength="3" maxlength="20" pattern="[a-z0-9_]+" autocomplete="username"></label>
<label>Email<input name="email" type="email" value="${escapeHtml(email)}" required maxlength="254" autocomplete="email"></label>
<label>Password<input name="password" type="password" required minlength="8" maxlength="128" autocomplete="new-password"></label>
<div class="cf-turnstile" data-sitekey="${escapeHtml(env.TURNSTILE_SITE_KEY)}" data-theme="dark"></div>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js" async defer></script>
<button class="btn" type="submit">Register</button>
</form>
<p class="muted">Already have an account? <a href="/login">Log in</a></p>`
}

function loginForm(login, error) {
  return `<h1>Log in</h1>
${errorLine(error)}
<form class="form" method="post" action="/login">
<p><a class="btn alt" href="/auth/github">Log in with GitHub</a></p>
<p class="muted"><a href="/forgot">Forgot your password?</a></p>
<label>Name or email<input name="login" value="${escapeHtml(login)}" required maxlength="254" autocomplete="username"></label>
<label>Password<input name="password" type="password" required maxlength="128" autocomplete="current-password"></label>
<button class="btn" type="submit">Log in</button>
</form>
<p class="muted">No account yet? <a href="/register">Register</a></p>`
}

async function registerPage(request, env) {
  const user = await currentUser(request, env)
  if (user) return redirect("/settings")
  return page("Register", null, registerForm(env, "", "", ""))
}

async function registerPost(request, env) {
  const form = await request.formData()
  const name = String(form.get("name") || "").trim().toLowerCase()
  const email = String(form.get("email") || "").trim()
  const password = String(form.get("password") || "")

  let error = ""
  if (!NAME_RE.test(name)) error = "Names are 3 to 20 letters, numbers or _."
  else if (email.length > 254 || !email.includes("@")) error = "That email doesn't look right."
  else if (password.length < 8 || password.length > 128) error = "Passwords are 8 to 128 characters."
  else if (!await passedBotCheck(request, env, form)) error = "The bot check failed. Try again."
  if (error !== "") return page("Register", null, registerForm(env, name, email, error), 400)

  const taken = await env.DB.prepare("SELECT name, email FROM users WHERE name = ? OR email = ?").bind(name, email).first()
  if (taken) {
    if (taken.name === name) error = "That name is taken."
    else error = "That email already has an account."
    return page("Register", null, registerForm(env, name, email, error), 400)
  }

  const salt = randomHex(16)
  const hash = await hashPassword(password, salt)
  const row = await env.DB.prepare(
    "INSERT INTO users (name, email, pass_hash, pass_salt, created) VALUES (?, ?, ?, ?, ?) RETURNING id"
  ).bind(name, email, hash, salt, now()).first()

  return startSession(env, row.id, "/settings")
}

async function loginPage(request, env) {
  const user = await currentUser(request, env)
  if (user) return redirect("/settings")
  return page("Log in", null, loginForm("", ""))
}

async function loginPost(request, env) {
  const form = await request.formData()
  const login = String(form.get("login") || "").trim()
  const password = String(form.get("password") || "")

  const key = await triesKey(request, "login")
  if (await tooManyTries(env, key, LOGIN_TRIES)) {
    return page("Log in", null, loginForm(login, "Too many tries. Wait 15 minutes and try again."), 429)
  }

  const user = await env.DB.prepare(
    "SELECT id, pass_hash, pass_salt, banned FROM users WHERE name = ? OR email = ?"
  ).bind(login.toLowerCase(), login).first()

  if (!user || user.banned !== 0 || !await checkPassword(user, password)) {
    await addTry(env, key, LOGIN_WINDOW)
    return page("Log in", null, loginForm(login, "Wrong name or password."), 401)
  }

  return startSession(env, user.id, "/settings")
}

async function logoutPost(request, env) {
  const token = readCookie(request, "session")
  if (token !== "") {
    const tokenHash = await sha256Hex(token)
    await env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?").bind(tokenHash).run()
  }
  return new Response(null, {
    status: 303,
    headers: {
      "Location": "/",
      "Set-Cookie": "session=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax"
    }
  })
}

function settingsBody(user, notice, error) {
  let top = errorLine(error)
  if (notice !== "") top = `<p class="notice">${escapeHtml(notice)}</p>`

  let github = `<p class="muted">Not connected.</p>
<p><a class="btn alt" href="/auth/github">Connect GitHub</a></p>`
  if (user.github_id !== null) github = `<p class="muted">Connected. You can log in with GitHub.</p>`

  let passwordTitle = "Change password"
  let currentField = `<label>Current password<input name="password" type="password" required maxlength="128" autocomplete="current-password"></label>`
  let deleteField = `<label>Password<input name="password" type="password" required maxlength="128" autocomplete="current-password"></label>`
  if (!user.has_password) {
    passwordTitle = "Set a password"
    currentField = ""
    deleteField = ""
  }

  return `<h1>Settings</h1>
${top}
<p>Logged in as <b>${escapeHtml(user.name)}</b> (${escapeHtml(user.email)}).</p>
<form method="post" action="/logout">
<button class="btn alt" type="submit">Log out</button>
</form>

<h2>GitHub</h2>
${github}

<h2>${passwordTitle}</h2>
<form class="form" method="post" action="/settings/password">
${currentField}
<label>New password<input name="new_password" type="password" required minlength="8" maxlength="128" autocomplete="new-password"></label>
<button class="btn" type="submit">${passwordTitle}</button>
</form>

<h2>Delete account</h2>
<p class="muted">This deletes your account and everything you uploaded. It can't be undone.</p>
<form class="form" method="post" action="/settings/delete">
<label>Type your name to confirm<input name="confirm" required maxlength="20" autocomplete="off"></label>
${deleteField}
<button class="btn danger" type="submit">Delete my account</button>
</form>`
}

async function settingsPage(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const done = new URL(request.url).searchParams.get("done")
  let notice = ""
  if (done === "password") notice = "Password saved."
  if (done === "github") notice = "GitHub connected."

  if (done === "deleted") notice = "Cart deleted."
  return page("Settings", user, settingsBody(user, notice, ""))
}

async function passwordPost(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const form = await request.formData()
  const password = String(form.get("password") || "")
  const newPassword = String(form.get("new_password") || "")

  if (newPassword.length < 8 || newPassword.length > 128) {
    return page("Settings", user, settingsBody(user, "", "Passwords are 8 to 128 characters."), 400)
  }

  const row = await env.DB.prepare("SELECT pass_hash, pass_salt FROM users WHERE id = ?").bind(user.id).first()
  if (row.pass_hash !== null && !await checkPassword(row, password)) {
    return page("Settings", user, settingsBody(user, "", "Wrong current password."), 401)
  }

  const salt = randomHex(16)
  const hash = await hashPassword(newPassword, salt)
  await env.DB.batch([
    env.DB.prepare("UPDATE users SET pass_hash = ?, pass_salt = ? WHERE id = ?").bind(hash, salt, user.id),
    env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(user.id)
  ])

  return startSession(env, user.id, "/settings?done=password")
}

async function deletePost(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const form = await request.formData()
  const confirm = String(form.get("confirm") || "").trim().toLowerCase()
  const password = String(form.get("password") || "")

  if (confirm !== user.name) {
    return page("Settings", user, settingsBody(user, "", "The name you typed doesn't match."), 400)
  }

  const row = await env.DB.prepare("SELECT pass_hash, pass_salt FROM users WHERE id = ?").bind(user.id).first()
  if (row.pass_hash !== null && !await checkPassword(row, password)) {
    return page("Settings", user, settingsBody(user, "", "Wrong password."), 401)
  }

  const carts = await env.DB.prepare("SELECT file_key FROM carts WHERE user_id = ?").bind(user.id).all()
  for (const cart of carts.results) {
    await env.CARTS.delete(cart.file_key)
  }

  await env.DB.batch([
    env.DB.prepare("DELETE FROM carts WHERE user_id = ?").bind(user.id),
    env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(user.id),
    env.DB.prepare("DELETE FROM users WHERE id = ?").bind(user.id)
  ])

  return new Response(null, {
    status: 303,
    headers: {
      "Location": "/",
      "Set-Cookie": "session=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax"
    }
  })
}

function githubRedirectUri(request) {
  return new URL(request.url).origin + "/auth/github/callback"
}

function githubError(user, text) {
  const body = `<h1>GitHub</h1>
${errorLine(text)}
<p><a href="/login">Back to log in</a></p>`
  return page("GitHub", user, body, 400)
}

async function githubStart(request, env) {
  const state = randomHex(16)
  const target = new URL("https://github.com/login/oauth/authorize")
  target.searchParams.set("client_id", env.GITHUB_CLIENT_ID)
  target.searchParams.set("redirect_uri", githubRedirectUri(request))
  target.searchParams.set("scope", "user:email")
  target.searchParams.set("state", state)
  return new Response(null, {
    status: 303,
    headers: {
      "Location": target.toString(),
      "Set-Cookie": `github_state=${state}; Path=/auth/github; Max-Age=600; HttpOnly; Secure; SameSite=Lax`
    }
  })
}

async function githubFetch(url, token) {
  const response = await fetch(url, {
    headers: {
      "Authorization": "Bearer " + token,
      "Accept": "application/vnd.github+json",
      "User-Agent": "rico16.com"
    }
  })
  if (!response.ok) return null
  return await response.json()
}

async function freeName(env, login) {
  let base = login.toLowerCase().replaceAll("-", "_").replace(/[^a-z0-9_]/g, "").slice(0, 20)
  while (base.length < 3) base += "_"
  let name = base
  for (let i = 0; i < 20; i++) {
    const taken = await env.DB.prepare("SELECT id FROM users WHERE name = ?").bind(name).first()
    if (!taken) return name
    name = base.slice(0, 15) + "_" + randomHex(2)
  }
  return null
}

async function githubCallback(request, env) {
  const user = await currentUser(request, env)
  const url = new URL(request.url)
  const code = url.searchParams.get("code") || ""
  const state = url.searchParams.get("state") || ""
  const savedState = readCookie(request, "github_state")
  if (code === "" || state === "" || !sameText(state, savedState)) {
    return githubError(user, "GitHub login expired. Try again.")
  }

  const tokenResponse = await fetch("https://github.com/login/oauth/access_token", {
    method: "POST",
    headers: { "Accept": "application/json", "Content-Type": "application/json", "User-Agent": "rico16.com" },
    body: JSON.stringify({
      client_id: env.GITHUB_CLIENT_ID,
      client_secret: env.GITHUB_CLIENT_SECRET,
      code: code,
      redirect_uri: githubRedirectUri(request)
    })
  })
  const tokenResult = await tokenResponse.json()
  if (!tokenResult.access_token) return githubError(user, "GitHub said no. Try again.")

  const profile = await githubFetch("https://api.github.com/user", tokenResult.access_token)
  const emails = await githubFetch("https://api.github.com/user/emails", tokenResult.access_token)
  if (!profile || !emails) return githubError(user, "Couldn't read your GitHub account. Try again.")

  let email = ""
  for (const entry of emails) {
    if (entry.primary && entry.verified) email = entry.email
  }

  const owner = await env.DB.prepare("SELECT id, banned FROM users WHERE github_id = ?").bind(profile.id).first()

  if (user) {
    if (owner && owner.id !== user.id) return githubError(user, "That GitHub account is connected to another RICO-16 account.")
    await env.DB.prepare("UPDATE users SET github_id = ? WHERE id = ?").bind(profile.id, user.id).run()
    return redirect("/settings?done=github")
  }

  if (owner) {
    if (owner.banned !== 0) return githubError(null, "This account is banned.")
    return startSession(env, owner.id, "/settings")
  }

  if (email === "") return githubError(null, "Your GitHub account needs a verified primary email.")

  const emailTaken = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(email).first()
  if (emailTaken) {
    return githubError(null, "An account already uses that email. Log in with your password, then connect GitHub in settings.")
  }

  const name = await freeName(env, profile.login)
  if (name === null) return githubError(null, "Couldn't find a free name. Register with a password instead.")

  const row = await env.DB.prepare(
    "INSERT INTO users (name, email, github_id, created) VALUES (?, ?, ?, ?) RETURNING id"
  ).bind(name, email, profile.id, now()).first()

  return startSession(env, row.id, "/settings")
}

function forgotForm(env, email, error) {
  return `<h1>Forgot your password</h1>
${errorLine(error)}
<p class="muted">Type the email of your account and we'll send you a link to pick a new password.</p>
<form class="form" method="post" action="/forgot">
<label>Email<input name="email" type="email" value="${escapeHtml(email)}" required maxlength="254" autocomplete="email"></label>
<div class="cf-turnstile" data-sitekey="${escapeHtml(env.TURNSTILE_SITE_KEY)}" data-theme="dark"></div>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js" async defer></script>
<button class="btn" type="submit">Send link</button>
</form>`
}

function resetForm(token, error) {
  return `<h1>Pick a new password</h1>
${errorLine(error)}
<form class="form" method="post" action="/reset">
<input type="hidden" name="token" value="${escapeHtml(token)}">
<label>New password<input name="new_password" type="password" required minlength="8" maxlength="128" autocomplete="new-password"></label>
<button class="btn" type="submit">Save password</button>
</form>`
}

async function forgotPage(request, env) {
  const user = await currentUser(request, env)
  if (user) return redirect("/settings")
  return page("Forgot your password", null, forgotForm(env, "", ""))
}

async function forgotPost(request, env) {
  const form = await request.formData()
  const email = String(form.get("email") || "").trim()

  const key = await triesKey(request, "forgot")
  if (await tooManyTries(env, key, FORGOT_TRIES)) {
    return page("Forgot your password", null, forgotForm(env, email, "Too many tries. Wait an hour and try again."), 429)
  }
  if (!await passedBotCheck(request, env, form)) {
    return page("Forgot your password", null, forgotForm(env, email, "The bot check failed. Try again."), 400)
  }
  await addTry(env, key, FORGOT_WINDOW)

  const user = await env.DB.prepare("SELECT id, name, email FROM users WHERE email = ? AND banned = 0").bind(email).first()
  if (user) {
    const token = randomHex(32)
    const tokenHash = await sha256Hex(token)
    await env.DB.batch([
      env.DB.prepare("DELETE FROM resets WHERE user_id = ?").bind(user.id),
      env.DB.prepare("INSERT INTO resets (token_hash, user_id, expires) VALUES (?, ?, ?)").bind(tokenHash, user.id, now() + RESET_MINUTES * 60)
    ])
    const link = new URL(request.url).origin + "/reset?token=" + token
    await env.EMAIL.send({
      to: user.email,
      from: env.MAIL_FROM,
      subject: "Your RICO-16 password",
      text: `Hi ${user.name},\n\nSomeone asked to reset the password of your RICO-16 account. If it was you, open this link in the next ${RESET_MINUTES} minutes to pick a new one:\n\n${link}\n\nIf it wasn't you, ignore this email and nothing changes.\n`
    })
  }

  const body = `<h1>Check your email</h1>
<p>If an account uses that email, we sent it a link to pick a new password. It works for ${RESET_MINUTES} minutes.</p>`
  return page("Check your email", null, body)
}

async function findReset(env, token) {
  if (token === "") return null
  const tokenHash = await sha256Hex(token)
  return await env.DB.prepare("SELECT token_hash, user_id FROM resets WHERE token_hash = ? AND expires > ?").bind(tokenHash, now()).first()
}

function resetExpired() {
  const body = `<h1>Link expired</h1>
<p>That link doesn't work any more. <a href="/forgot">Ask for a new one</a>.</p>`
  return page("Link expired", null, body, 400)
}

async function resetPage(request, env) {
  const token = new URL(request.url).searchParams.get("token") || ""
  const reset = await findReset(env, token)
  if (!reset) return resetExpired()
  return page("Pick a new password", null, resetForm(token, ""))
}

async function resetPost(request, env) {
  const form = await request.formData()
  const token = String(form.get("token") || "")
  const newPassword = String(form.get("new_password") || "")

  const reset = await findReset(env, token)
  if (!reset) return resetExpired()

  if (newPassword.length < 8 || newPassword.length > 128) {
    return page("Pick a new password", null, resetForm(token, "Passwords are 8 to 128 characters."), 400)
  }

  const salt = randomHex(16)
  const hash = await hashPassword(newPassword, salt)
  await env.DB.batch([
    env.DB.prepare("UPDATE users SET pass_hash = ?, pass_salt = ? WHERE id = ?").bind(hash, salt, reset.user_id),
    env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(reset.user_id),
    env.DB.prepare("DELETE FROM resets WHERE user_id = ?").bind(reset.user_id)
  ])

  return startSession(env, reset.user_id, "/settings?done=password")
}

function licenceOptions(selected) {
  let out = ""
  for (const licence of LICENCES) {
    const mark = licence === selected ? " selected" : ""
    out += `<option${mark}>${escapeHtml(licence)}</option>`
  }
  return out
}

function cartInputs(fields) {
  const wip = fields.status === "wip" ? " checked" : ""
  return `<label>Title<input name="title" value="${escapeHtml(fields.title)}" required maxlength="40"></label>
<label>Description<textarea name="description" rows="6" maxlength="2000">${escapeHtml(fields.description)}</textarea></label>
<label>Tags, up to 5, split by commas<input name="tags" value="${escapeHtml(fields.tags)}" maxlength="120" placeholder="platformer, puzzle"></label>
<label class="check"><input name="status" type="checkbox" value="wip"${wip}> Work in progress</label>
<label>Licence<select name="licence">${licenceOptions(fields.licence)}</select></label>
<p class="muted">Your game stays yours: the code, the art, the sound, all of it. Uploading only lets rico16.com host it, show it and run it in the browser. Pick an open licence only if you want others to reuse it.</p>`
}

function uploadForm(env, fields, error) {
  return `<h1>Upload a cart</h1>
${errorLine(error)}
<p class="muted">Save your game as a .r16.png in RICO-16 and upload that file. The picture on it is what people see in the list.</p>
<form class="form" method="post" action="/upload" enctype="multipart/form-data">
<label>Cart file (.r16.png)<input name="file" type="file" accept=".png,image/png" required></label>
${cartInputs(fields)}
<div class="cf-turnstile" data-sitekey="${escapeHtml(env.TURNSTILE_SITE_KEY)}" data-theme="dark"></div>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js" async defer></script>
<button class="btn" type="submit">Upload</button>
</form>`
}

async function uploadPage(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const fields = { title: "", description: "", tags: "", status: "finished", licence: LICENCES[0] }
  return page("Upload", user, uploadForm(env, fields, ""))
}

function cleanTags(text) {
  const tags = []
  for (const part of text.toLowerCase().split(",")) {
    const tag = part.trim().replace(/[^a-z0-9 -]/g, "").replace(/ +/g, "-").slice(0, 20)
    if (tag !== "" && !tags.includes(tag)) tags.push(tag)
  }
  return tags.slice(0, 5)
}

function looksLikeCart(bytes) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10]
  if (bytes.length < 33) return false
  for (let i = 0; i < 8; i++) {
    if (bytes[i] !== signature[i]) return false
  }
  if (String.fromCharCode(bytes[12], bytes[13], bytes[14], bytes[15]) !== "IHDR") return false
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  return view.getUint32(16) === 256 && view.getUint32(20) === 256 && bytes[24] === 8 && bytes[25] === 6
}

async function freeSlug(env, title) {
  let base = title.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40)
  if (base === "") base = "cart"
  let slug = base
  for (let i = 2; i < 100; i++) {
    const taken = await env.DB.prepare("SELECT id FROM carts WHERE slug = ?").bind(slug).first()
    if (!taken) return slug
    slug = base + "-" + i
  }
  return base + "-" + randomHex(3)
}

function readCartFields(form) {
  const fields = {
    title: String(form.get("title") || "").trim(),
    description: String(form.get("description") || "").trim(),
    tags: String(form.get("tags") || ""),
    status: form.get("status") === "wip" ? "wip" : "finished",
    licence: String(form.get("licence") || "")
  }

  let error = ""
  if (fields.title === "" || fields.title.length > 40) error = "Titles are 1 to 40 characters."
  else if (fields.description.length > 2000) error = "Descriptions are up to 2000 characters."
  else if (!LICENCES.includes(fields.licence)) error = "Pick a licence from the list."
  return [fields, error]
}

function hasFile(file) {
  return file && typeof file !== "string" && file.size > 0
}

async function readCartFile(file) {
  if (file.size > MAX_CART_BYTES) return [null, "That file is too big for a cart."]
  const bytes = new Uint8Array(await file.arrayBuffer())
  if (!looksLikeCart(bytes)) return [null, "That isn't a .r16.png cart. Save it from RICO-16 with save name.r16.png."]
  return [bytes, ""]
}

function newFileKey(slug) {
  return "carts/" + slug + "-" + randomHex(4) + ".r16.png"
}

async function uploadPost(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const form = await request.formData()
  const file = form.get("file")
  let [fields, error] = readCartFields(form)
  if (error === "" && !hasFile(file)) error = "Pick a .r16.png file."
  if (error !== "") return page("Upload", user, uploadForm(env, fields, error), 400)

  const key = "upload:" + user.id
  if (await tooManyTries(env, key, UPLOADS_PER_DAY)) {
    return page("Upload", user, uploadForm(env, fields, "That's 10 uploads today. Try again tomorrow."), 429)
  }
  if (!await passedBotCheck(request, env, form)) {
    return page("Upload", user, uploadForm(env, fields, "The bot check failed. Try again."), 400)
  }

  const [bytes, fileError] = await readCartFile(file)
  if (fileError !== "") return page("Upload", user, uploadForm(env, fields, fileError), 400)

  await addTry(env, key, 24 * 60 * 60)

  const slug = await freeSlug(env, fields.title)
  const fileKey = newFileKey(slug)
  await env.CARTS.put(fileKey, bytes, { httpMetadata: { contentType: "image/png" } })

  const t = now()
  await env.DB.prepare(
    "INSERT INTO carts (slug, user_id, title, description, tags, status, licence, file_key, bytes, created, updated) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).bind(slug, user.id, fields.title, fields.description, cleanTags(fields.tags).join(","), fields.status, fields.licence, fileKey, bytes.length, t, t).run()

  return redirect("/c/" + slug)
}

async function findCart(env, slug) {
  return await env.DB.prepare(
    "SELECT carts.*, users.name AS creator FROM carts JOIN users ON users.id = carts.user_id WHERE carts.slug = ? AND carts.hidden = 0"
  ).bind(slug).first()
}

async function cartFilePage(request, env, slug) {
  const cart = await findCart(env, slug)
  if (!cart) return new Response("Not found", { status: 404 })
  const object = await env.CARTS.get(cart.file_key)
  if (!object) return new Response("Not found", { status: 404 })

  const headers = {
    "Content-Type": "image/png",
    "Cache-Control": "public, max-age=300",
    "X-Content-Type-Options": "nosniff"
  }
  if (new URL(request.url).searchParams.has("download")) {
    headers["Content-Disposition"] = `attachment; filename="${cart.slug}.r16.png"`
  }
  return new Response(object.body, { headers: headers })
}

function notFound(user) {
  const body = `<h1>Not found</h1>
<p>There's no cart here. <a href="/">Back home</a></p>`
  return page("Not found", user, body, 404)
}

async function cartPage(request, env, slug) {
  const user = await currentUser(request, env)
  const cart = await findCart(env, slug)
  if (!cart) return notFound(user)

  let tags = ""
  for (const tag of cart.tags.split(",")) {
    if (tag !== "") tags += `<span class="pill">${escapeHtml(tag)}</span>`
  }
  let status = ""
  if (cart.status === "wip") status = `<span class="pill">work in progress</span>`

  const file = `/c/${cart.slug}.r16.png?v=${cart.updated}`
  let edit = ""
  if (user && user.id === cart.user_id) edit = `<a class="btn alt" href="/c/${cart.slug}/edit">Edit</a>`
  const body = `<h1>${escapeHtml(cart.title)}</h1>
<p class="muted">by ${escapeHtml(cart.creator)} ${status}</p>
<div class="monitor ph">
<span class="ph-label">monitor.png</span>
<iframe class="screen" src="/player/?cart=${encodeURIComponent(file)}" title="${escapeHtml(cart.title)}" allow="fullscreen; gamepad; autoplay"></iframe>
</div>
<p class="buttons-left">
<a class="btn" href="${file}&download">Download .r16.png</a>
${edit}
</p>
<div class="description">${escapeHtml(cart.description)}</div>
<p>${tags}</p>
<p class="muted">Licence: ${escapeHtml(cart.licence)}</p>`
  return page(cart.title, user, body)
}

function editForm(cart, fields, error) {
  return `<h1>Edit ${escapeHtml(cart.title)}</h1>
${errorLine(error)}
<form class="form" method="post" action="/c/${cart.slug}/edit" enctype="multipart/form-data">
<label>New version (.r16.png), leave empty to keep the current one<input name="file" type="file" accept=".png,image/png"></label>
${cartInputs(fields)}
<button class="btn" type="submit">Save</button>
</form>
<p><a href="/c/${cart.slug}">Back to the cart</a></p>

<h2>Delete cart</h2>
<p class="muted">This deletes the cart and its file. It can't be undone.</p>
<form class="form" method="post" action="/c/${cart.slug}/delete">
<label>Type ${escapeHtml(cart.slug)} to confirm<input name="confirm" required maxlength="60" autocomplete="off"></label>
<button class="btn danger" type="submit">Delete this cart</button>
</form>`
}

async function ownCart(request, env, slug) {
  const user = await currentUser(request, env)
  if (!user) return [null, null]
  const cart = await findCart(env, slug)
  if (!cart || cart.user_id !== user.id) return [user, null]
  return [user, cart]
}

async function editPage(request, env, slug) {
  const [user, cart] = await ownCart(request, env, slug)
  if (!user) return redirect("/login")
  if (!cart) return notFound(user)
  const fields = { title: cart.title, description: cart.description, tags: cart.tags.replaceAll(",", ", "), status: cart.status, licence: cart.licence }
  return page("Edit " + cart.title, user, editForm(cart, fields, ""))
}

async function editPost(request, env, slug) {
  const [user, cart] = await ownCart(request, env, slug)
  if (!user) return redirect("/login")
  if (!cart) return notFound(user)
  const form = await request.formData()
  const file = form.get("file")
  const [fields, error] = readCartFields(form)
  if (error !== "") return page("Edit " + cart.title, user, editForm(cart, fields, error), 400)

  let fileKey = cart.file_key
  let size = cart.bytes
  if (hasFile(file)) {
    const key = "upload:" + user.id
    if (await tooManyTries(env, key, UPLOADS_PER_DAY)) {
      return page("Edit " + cart.title, user, editForm(cart, fields, "That's 10 uploads today. Try again tomorrow."), 429)
    }
    const [bytes, fileError] = await readCartFile(file)
    if (fileError !== "") return page("Edit " + cart.title, user, editForm(cart, fields, fileError), 400)
    await addTry(env, key, 24 * 60 * 60)

    fileKey = newFileKey(cart.slug)
    size = bytes.length
    await env.CARTS.put(fileKey, bytes, { httpMetadata: { contentType: "image/png" } })
    await env.CARTS.delete(cart.file_key)
  }

  await env.DB.prepare(
    "UPDATE carts SET title = ?, description = ?, tags = ?, status = ?, licence = ?, file_key = ?, bytes = ?, updated = ? WHERE id = ?"
  ).bind(fields.title, fields.description, cleanTags(fields.tags).join(","), fields.status, fields.licence, fileKey, size, now(), cart.id).run()

  return redirect("/c/" + cart.slug)
}

async function deleteCartPost(request, env, slug) {
  const [user, cart] = await ownCart(request, env, slug)
  if (!user) return redirect("/login")
  if (!cart) return notFound(user)
  const form = await request.formData()
  if (String(form.get("confirm") || "").trim() !== cart.slug) {
    const fields = { title: cart.title, description: cart.description, tags: cart.tags.replaceAll(",", ", "), status: cart.status, licence: cart.licence }
    return page("Edit " + cart.title, user, editForm(cart, fields, "Type the cart's name to delete it."), 400)
  }

  await env.CARTS.delete(cart.file_key)
  await env.DB.prepare("DELETE FROM carts WHERE id = ?").bind(cart.id).run()
  return redirect("/settings?done=deleted")
}

function likeText(text) {
  return "%" + text.replaceAll("\\", "\\\\").replaceAll("%", "\\%").replaceAll("_", "\\_") + "%"
}

function tabLink(tab, current, q) {
  const mark = tab[0] === current ? ` class="here"` : ""
  let href = "/?tab=" + tab[0]
  if (q !== "") href += "&q=" + encodeURIComponent(q)
  return `<a${mark} href="${href}">${tab[1]}</a>`
}

function cartCard(cart) {
  const plays = cart.plays === 1 ? "1 play" : cart.plays + " plays"
  return `<a class="card-cart" href="/c/${cart.slug}">
<span class="cart-frame ph"><span class="ph-label">cart_frame.png</span><img src="/c/${cart.slug}.r16.png?v=${cart.updated}" alt="" width="256" height="256" loading="lazy"></span>
<b>${escapeHtml(cart.title)}</b>
<span class="muted">by ${escapeHtml(cart.creator)} &middot; ${plays}</span>
</a>`
}

async function homePage(request, env) {
  const user = await currentUser(request, env)
  const url = new URL(request.url)
  const q = (url.searchParams.get("q") || "").trim().slice(0, 40)
  let tab = url.searchParams.get("tab") || ""
  let pageNumber = parseInt(url.searchParams.get("page") || "1", 10)
  if (!(pageNumber >= 1)) pageNumber = 1

  if (tab === "") {
    const featured = await env.DB.prepare("SELECT id FROM carts WHERE featured = 1 AND hidden = 0 LIMIT 1").first()
    tab = featured ? "featured" : "new"
  }

  let where = "carts.hidden = 0"
  let order = "carts.created DESC"
  if (tab === "featured") {
    where += " AND carts.featured = 1"
    order = "carts.updated DESC"
  } else if (tab === "top") {
    order = "(carts.rating_sum + 15.0) / (carts.rating_count + 5) DESC, carts.rating_count DESC, carts.created DESC"
  } else if (tab === "played") {
    order = "carts.plays DESC, carts.created DESC"
  } else if (tab === "wip") {
    where += " AND carts.status = 'wip'"
  } else {
    tab = "new"
  }

  const binds = []
  if (q !== "") {
    where += " AND (carts.title LIKE ? ESCAPE '\\' OR carts.tags LIKE ? ESCAPE '\\' OR users.name LIKE ? ESCAPE '\\')"
    const like = likeText(q.toLowerCase())
    binds.push(like, like, like)
  }
  binds.push(PAGE_SIZE + 1, (pageNumber - 1) * PAGE_SIZE)

  const rows = await env.DB.prepare(
    `SELECT carts.slug, carts.title, carts.plays, carts.updated, users.name AS creator FROM carts JOIN users ON users.id = carts.user_id WHERE ${where} ORDER BY ${order} LIMIT ? OFFSET ?`
  ).bind(...binds).all()

  let cards = ""
  for (const cart of rows.results.slice(0, PAGE_SIZE)) {
    cards += cartCard(cart)
  }
  if (cards === "") cards = `<p class="muted">No carts here yet.</p>`

  let tabs = ""
  for (const t of TABS) {
    tabs += tabLink(t, tab, q)
  }

  let pager = ""
  let base = "/?tab=" + tab
  if (q !== "") base += "&q=" + encodeURIComponent(q)
  if (pageNumber > 1) pager += `<a class="btn alt" href="${base}&page=${pageNumber - 1}">Newer</a>`
  if (rows.results.length > PAGE_SIZE) pager += `<a class="btn alt" href="${base}&page=${pageNumber + 1}">More</a>`

  const body = `<div class="hero">
<div class="title-logo ph"><span class="ph-label">title_logo.png</span></div>
<p>RICO-16, the spiritual successor to PICO-8</p>
<p class="muted">a fantasy console for Linux and Windows. make small games in Lua with SNES-era limits and export them for desktop or the web.</p>
<p class="muted">share your game here and anyone can play it in the browser.</p>
<div class="buttons">
<a class="btn" href="https://efematt.itch.io/rico16">Download</a>
<a class="btn alt" href="/learn">Learn</a>
<a class="btn alt" href="/upload">Upload a cart</a>
</div>
</div>

<form class="search" method="get" action="/">
<input type="hidden" name="tab" value="${tab}">
<input name="q" value="${escapeHtml(q)}" maxlength="40" placeholder="search titles, tags, creators">
<button class="btn alt" type="submit">Search</button>
</form>

<nav class="tabs">${tabs}</nav>
<div class="cart-grid">
${cards}
</div>
<p class="buttons-left">${pager}</p>`
  return page("RICO-16, the spiritual successor to PICO-8", user, body)
}

async function playPost(request, env, slug) {
  const cart = await env.DB.prepare("SELECT id FROM carts WHERE slug = ? AND hidden = 0").bind(slug).first()
  if (!cart) return new Response(null, { status: 404 })

  const day = Math.floor(now() / 86400)
  const ip = request.headers.get("CF-Connecting-IP") || "local"
  const visitor = await sha256Hex(ip + ":" + day)
  const result = await env.DB.prepare("INSERT OR IGNORE INTO plays (cart_id, day, visitor) VALUES (?, ?, ?)").bind(cart.id, day, visitor).run()
  if (result.meta.changes === 1) {
    await env.DB.prepare("UPDATE carts SET plays = plays + 1 WHERE id = ?").bind(cart.id).run()
  }
  return new Response(null, { status: 204 })
}