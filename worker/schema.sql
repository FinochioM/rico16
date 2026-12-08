CREATE TABLE users (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL UNIQUE COLLATE NOCASE,
  pass_hash TEXT,
  pass_salt TEXT,
  github_id INTEGER UNIQUE,
  bio TEXT NOT NULL DEFAULT '',
  avatar_key TEXT,
  banner_key TEXT,
  links TEXT NOT NULL DEFAULT '',
  role TEXT NOT NULL DEFAULT 'user',
  banned INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL
);

CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires INTEGER NOT NULL
);

CREATE INDEX sessions_user ON sessions(user_id);


CREATE TABLE tries (
  key TEXT PRIMARY KEY,
  count INTEGER NOT NULL,
  reset_at INTEGER NOT NULL
);


CREATE TABLE resets (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires INTEGER NOT NULL
);


CREATE TABLE carts (
  id INTEGER PRIMARY KEY,
  slug TEXT NOT NULL UNIQUE,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  tags TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'finished',
  licence TEXT NOT NULL,
  file_key TEXT NOT NULL,
  bytes INTEGER NOT NULL,
  plays INTEGER NOT NULL DEFAULT 0,
  rating_sum INTEGER NOT NULL DEFAULT 0,
  rating_count INTEGER NOT NULL DEFAULT 0,
  featured INTEGER NOT NULL DEFAULT 0,
  hidden INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL,
  updated INTEGER NOT NULL
);

CREATE INDEX carts_user ON carts(user_id);
CREATE INDEX carts_created ON carts(created);


CREATE TABLE plays (
  cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE,
  day INTEGER NOT NULL,
  visitor TEXT NOT NULL,
  PRIMARY KEY (cart_id, day, visitor)
);


CREATE TABLE ratings (
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE,
  stars INTEGER NOT NULL,
  created INTEGER NOT NULL,
  PRIMARY KEY (user_id, cart_id)
);

CREATE TABLE comments (
  id INTEGER PRIMARY KEY,
  cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  created INTEGER NOT NULL,
  edited INTEGER,
  hidden INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX comments_cart ON comments(cart_id);


CREATE TABLE reports (
  id INTEGER PRIMARY KEY,
  cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE,
  comment_id INTEGER,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  created INTEGER NOT NULL,
  done INTEGER NOT NULL DEFAULT 0
);