const SESSION_DAYS = 30
const PBKDF2_ITERATIONS = 100000
const NAME_RE = /^[a-z0-9_]{3,20}$/

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    const path = url.pathname
    const method = request.method

    if (method === "POST" && request.headers.get("Origin") !== url.origin) {
      return new Response("Bad origin", { status: 403 })
    }

    if (path === "/register" && method === "GET") return registerPage(request, env)
    if (path === "/register" && method === "POST") return registerPost(request, env)
    if (path === "/login" && method === "GET") return loginPage(request, env)
    if (path === "/login" && method === "POST") return loginPost(request, env)
    if (path === "/logout" && method === "POST") return logoutPost(request, env)
    if (path === "/settings" && method === "GET") return settingsPage(request, env)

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
    "SELECT users.id, users.name, users.email, users.role FROM sessions JOIN users ON users.id = sessions.user_id WHERE sessions.token_hash = ? AND sessions.expires > ? AND users.banned = 0"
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
    account = `<a href="/settings">${escapeHtml(user.name)}</a>`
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
      "Content-Security-Policy": "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; frame-ancestors 'none'",
      "Cache-Control": "no-store"
    }
  })
}

function errorLine(error) {
  if (error === "") return ""
  return `<p class="error">${escapeHtml(error)}</p>`
}

function registerForm(name, email, error) {
  return `<h1>Register</h1>
${errorLine(error)}
<form class="form" method="post" action="/register">
<label>Name<input name="name" value="${escapeHtml(name)}" required minlength="3" maxlength="20" pattern="[a-z0-9_]+" autocomplete="username"></label>
<label>Email<input name="email" type="email" value="${escapeHtml(email)}" required maxlength="254" autocomplete="email"></label>
<label>Password<input name="password" type="password" required minlength="8" maxlength="128" autocomplete="new-password"></label>
<button class="btn" type="submit">Register</button>
</form>
<p class="muted">Already have an account? <a href="/login">Log in</a></p>`
}

function loginForm(login, error) {
  return `<h1>Log in</h1>
${errorLine(error)}
<form class="form" method="post" action="/login">
<label>Name or email<input name="login" value="${escapeHtml(login)}" required maxlength="254" autocomplete="username"></label>
<label>Password<input name="password" type="password" required maxlength="128" autocomplete="current-password"></label>
<button class="btn" type="submit">Log in</button>
</form>
<p class="muted">No account yet? <a href="/register">Register</a></p>`
}

async function registerPage(request, env) {
  const user = await currentUser(request, env)
  if (user) return redirect("/settings")
  return page("Register", null, registerForm("", "", ""))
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
  if (error !== "") return page("Register", null, registerForm(name, email, error), 400)

  const taken = await env.DB.prepare("SELECT name, email FROM users WHERE name = ? OR email = ?").bind(name, email).first()
  if (taken) {
    if (taken.name === name) error = "That name is taken."
    else error = "That email already has an account."
    return page("Register", null, registerForm(name, email, error), 400)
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

  const user = await env.DB.prepare(
    "SELECT id, pass_hash, pass_salt, banned FROM users WHERE name = ? OR email = ?"
  ).bind(login.toLowerCase(), login).first()

  if (!user || user.pass_hash === null || user.banned !== 0) {
    return page("Log in", null, loginForm(login, "Wrong name or password."), 401)
  }

  const hash = await hashPassword(password, user.pass_salt)
  if (!sameText(hash, user.pass_hash)) {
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

async function settingsPage(request, env) {
  const user = await currentUser(request, env)
  if (!user) return redirect("/login")
  const body = `<h1>Settings</h1>
<p>Logged in as <b>${escapeHtml(user.name)}</b> (${escapeHtml(user.email)}).</p>
<form method="post" action="/logout">
<button class="btn alt" type="submit">Log out</button>
</form>`
  return page("Settings", user, body)
}
