-- schemat bazy - komunikator E2EE + packager
-- zero-knowledge: serwer widzi tylko ciphertext (poza flagą status bo to bez sensu)

-- TODO:
-- - panic button kasuje dane tylko u mnie czy globalnie? na razie zakładam globalnie
-- - flaga file w messages = tylko odnośnik do packages.id? tak to na razie robię
-- - wymóg obu online do handshake'u - na razie zakładam że jest

-- ENUMY

CREATE TYPE token_status AS ENUM ('active', 'used', 'rejected', 'expired');
CREATE TYPE package_status AS ENUM ('pending', 'accepted', 'rejected', 'expired');

-- payload w messages: status / enc / msg / file (patrz notatki z figmy)
CREATE TYPE message_flag AS ENUM ('status', 'enc', 'msg', 'file');

-- trigger do auto-update updated_at
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- USERS

CREATE TABLE public.users (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username              VARCHAR(32) UNIQUE NOT NULL,
  password_hash         TEXT NOT NULL,        -- argon2id
  public_key            TEXT NOT NULL,        -- RSA-OAEP do packagera
  recovery_phrase_hash  TEXT,                 -- sam hash, keygen na froncie
  created_at            TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- SESSIONS

CREATE TABLE public.sessions (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  refresh_token_hash  TEXT UNIQUE NOT NULL,
  user_agent          TEXT,
  ip_address          INET,
  created_at          TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  last_used_at        TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  expires_at          TIMESTAMPTZ NOT NULL,
  revoked_at          TIMESTAMPTZ
);

CREATE INDEX idx_sessions_user ON public.sessions(user_id);
CREATE INDEX idx_sessions_lookup ON public.sessions(refresh_token_hash) WHERE revoked_at IS NULL;

-- MESSAGES
-- jeden strumień na handshake (status/enc) i właściwe wiadomości (msg/file)
-- payload zależny od flag:
--   status -> plaintext ('ready' / 'destroyed')
--   enc    -> klucz publiczny sesji ecdh
--   msg    -> ciphertext
--   file   -> zaszyfrowany odnośnik do packages.id

CREATE TABLE public.messages (
  id  UUID PRIMARY KEY DEFAULT gen_random_uuid(),

  sender_id     UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  recipient_id  UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,

  flag     message_flag NOT NULL,
  payload  TEXT NOT NULL,

  is_read     BOOLEAN DEFAULT FALSE NOT NULL,
  created_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL,

  CHECK (sender_id <> recipient_id)
);

-- indeks pod historię pary A<->B bez OR:
-- WHERE LEAST(sender_id,recipient_id)=LEAST($a,$b) AND GREATEST(...)=GREATEST($a,$b)
CREATE INDEX idx_messages_pair_created
  ON public.messages (LEAST(sender_id, recipient_id), GREATEST(sender_id, recipient_id), created_at);

CREATE INDEX idx_messages_unread ON public.messages(recipient_id) WHERE is_read = FALSE;

-- RECIPIENT_TOKENS
-- token odbiorcy w packagerze

CREATE TABLE public.recipient_tokens (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  token_hash  TEXT UNIQUE NOT NULL,
  status      token_status DEFAULT 'active' NOT NULL,
  created_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  expires_at  TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '7 days') NOT NULL
);

CREATE TRIGGER trg_tokens_updated_at
  BEFORE UPDATE ON public.recipient_tokens
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX idx_tokens_lookup ON public.recipient_tokens(token_hash);

-- potem w node zmiana active->used musi być globalna (UPDATE ... WHERE status='active' RETURNING id) żeby nie było race condition

-- PACKAGES

CREATE TABLE public.packages (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),

  sender_id       UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  recipient_id    UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  token_used_id   UUID REFERENCES public.recipient_tokens(id) ON DELETE SET NULL,

  encrypted_payload   TEXT NOT NULL,   -- zaszyfrowany klucz symetryczny / manifest
  encrypted_metadata  TEXT,            -- nazwa pliku, rozmiar, tytuł itp - zaszyfrowane
  file_path           TEXT NOT NULL,   -- ścieżka w storage

  status      package_status DEFAULT 'pending' NOT NULL,

  created_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  expires_at  TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '2 days') NOT NULL,

  CHECK (sender_id <> recipient_id)
);

CREATE TRIGGER trg_packages_updated_at
  BEFORE UPDATE ON public.packages
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX idx_packages_recipient_status ON public.packages(recipient_id, status);

-- RLS
-- backend w node przez service_role więc RLS go bezpośrednio nie dotyczy, ale frontend przez anon_role już tak
-- polityki dopiszę po ogarnięciu bucketów

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipient_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;