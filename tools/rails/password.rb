# frozen_string_literal: true
# The low cost keeps this synthetic compatibility check fast.
require "bcrypt"
sample = "blood ruby test fixture"
salt = BCrypt::Engine.generate_salt(4)
p [salt.encoding.name, salt.bytesize, BCrypt::Engine.valid_salt?(salt)]
hash = BCrypt::Engine.hash_secret(sample, salt)
p [hash.encoding.name, hash.bytesize, BCrypt::Password.valid_hash?(hash)]
a = BCrypt::Password.new(hash)
p [a == sample, a == "other", a.cost, a.salt == salt, a.version]
b = BCrypt::Password.create("café", cost: 4)
p [b == "café", b == "cafe", b.cost, b.bytesize]
p [b == b, b.is_password?("café"), a != sample]
p [BCrypt::Engine.respond_to?(:__bc_crypt), BCrypt::Engine.respond_to?(:__bc_salt)]
begin
  BCrypt::Engine.hash_secret(sample, "")
rescue => error
  p error.class
end
begin
  BCrypt::Password.new("not a hash")
rescue => error
  p error.class
end
begin
  BCrypt::Engine.hash_secret("bad\0test", salt)
rescue => error
  p error.class
end
GC.start
p [a == sample, b == "café"]
