# Session JWT — HS256 only. The session has no server-side state: every
# request verifies the cookie's signature and expiry. Refresh rotation and
# immediate revocation are out of scope; expiry is the revocation ceiling.
#
# The signing key and TTL are app settings: `Snails.app.session_secret!` and
# `Snails.app.session_ttl_seconds`. Read them at call time; a boot-time
# constant would freeze a value a late deployment supplies.
require "base64"
require "openssl"

module SessionToken
  VERSION = 1

  class DecodeError < StandardError
  end

  def self.encode(subject, expires_at = nil)
    now = Time.now.to_i
    exp = expires_at.nil? ? now + Snails.app.session_ttl_seconds : expires_at
    payload = {
      "sub" => subject,
      "iat" => now,
      "exp" => exp,
      "ver" => VERSION
    }
    header = { "alg" => "HS256", "typ" => "JWT" }
    signing_input = b64url(JSON.generate(header)) + "." + b64url(JSON.generate(payload))
    signing_input + "." + signature(signing_input)
  end

  def self.decode(token)
    parts = token.to_s.split(".")
    if parts.length != 3
      raise DecodeError, "malformed token"
    end
    header = parse_segment(parts[0], "invalid header")
    if header["alg"] != "HS256"
      raise DecodeError, "unsupported algorithm"
    end
    if !Snails::Security.secure_compare(parts[2], signature(parts[0] + "." + parts[1]))
      raise DecodeError, "signature mismatch"
    end
    payload = parse_segment(parts[1], "invalid payload")
    if payload["ver"] != VERSION
      raise DecodeError, "unsupported token version"
    end
    exp = payload["exp"]
    if !exp.is_a?(Integer) || Time.now.to_i > exp
      raise DecodeError, "token expired"
    end
    payload
  end

  def self.signature(data)
    b64url(OpenSSL::HMAC.digest("SHA256", Snails.app.session_secret!, data))
  end

  def self.b64url(raw)
    Base64.strict_encode64(raw).tr("+/", "-_").delete("=")
  end

  def self.b64url_decode(segment)
    padded = segment
    while padded.length % 4 != 0
      padded += "="
    end
    Base64.urlsafe_decode64(padded)
  end

  def self.parse_segment(segment, message)
    parsed = JSON.parse(b64url_decode(segment))
    if !parsed.is_a?(Hash)
      raise DecodeError, message
    end
    parsed
  rescue StandardError
    raise DecodeError, message
  end

  private_class_method :signature, :b64url, :b64url_decode, :parse_segment
end
