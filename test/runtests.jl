################################################################################
# MIT License
#
# Copyright (c) 2021 Hajime Nakagami
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
################################################################################
using Test, Firebird, TimeZones, DBInterface, Tables, Dates, Decimals, Sockets

const DEBUG_PRIVATE_KEY =
    big"0x60975527035CF2AD1989806F0407210BC81EDC04E2762A56AFD529DDDA2D4393"
const DEBUG_SALT =
    hex2bytes("02E268803000000079A478A700000002D1A6979000000026E1601C000000054F")
const TEST_DB_NAME = string(tempname(), ".fdb")

@testset "connection" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
        timezone = "Asia/Tokyo",
    )
    DBInterface.execute(
        conn,
        raw"""
      CREATE TABLE foo (
          a INTEGER NOT NULL,
          b VARCHAR(30) NOT NULL UNIQUE,
          c CHAR(1024),
          d DECIMAL(16,3) DEFAULT -0.123,
          e DATE DEFAULT '1967-08-11',
          f TIMESTAMP DEFAULT '1967-08-11 23:45:01.1234',
          g TIME DEFAULT '23:45:01.1234',
          h BLOB SUB_TYPE 0,
          i DOUBLE PRECISION DEFAULT 0.0,
          j FLOAT DEFAULT 0.0,
          k BOOLEAN DEFAULT TRUE,
          PRIMARY KEY (a),
          CONSTRAINT CHECK_A CHECK (a <> 0)
      )""",
    )
    if get(ENV, "EXPECT_DUAL_WIRE_CRYPT", "0") == "1"
        @test conn.wire_crypt_version == 2
    end
    DBInterface.execute(
        conn,
        raw"""
      CREATE TABLE bar (
          a BIGINT,
          b BIGINT,
          c BIGINT,
          d BIGINT,
          e BIGINT,
          f BIGINT,
          g BIGINT,
          h BIGINT,
          i BIGINT,
          j BIGINT,
          k BIGINT,
          l BIGINT,
          m BIGINT,
          n BIGINT,
          o BIGINT,
          p BIGINT,
          q BIGINT,
          r BIGINT,
          s BIGINT,
          t BIGINT,
          u BIGINT,
          v BIGINT,
          w BIGINT,
          x BIGINT,
          y BIGINT,
          z BIGINT
      )""",
    )
    DBInterface.close!(conn)

    conn =
        DBInterface.connect(Firebird.Connection, "localhost", user, password, TEST_DB_NAME)
    DBInterface.execute(
        conn,
        raw"insert into foo(a, b, c, h, k) values (1, 'a', 'b', 'This is a pen', TRUE)",
    )
    DBInterface.execute(conn, raw"insert into foo(a, b, c, h, k) values (2, 'A', 'B', NULL, FALSE)")

    expected = (
        A = Int32[1, 2],
        B = String["a", "A"],
        C = Union{Missing,String}["b", "B"],
        D = Union{Missing,Decimal}[
            parse(Decimal, "-0.123"),
            parse(Decimal, "-0.123"),
        ],
        E = Union{Missing,Dates.Date}[Dates.Date("1967-08-11"), Dates.Date("1967-08-11")],
        F = Union{Missing,Dates.DateTime}[
            Dates.DateTime("1967-08-11T23:45:01.123"),
            Dates.DateTime("1967-08-11T23:45:01.123"),
        ],
        G = Union{Missing,Dates.Time}[
            Dates.Time("23:45:01.123"),
            Dates.Time("23:45:01.123"),
        ],
        H = Union{Missing,Vector{UInt8}}[Vector{UInt8}("This is a pen"), missing],
        I = Union{Missing,Float64}[Float64(0.0), Float64(0.0)],
        J = Union{Missing,Float32}[Float32(0.0), Float32(0.0)],
        K = Union{Missing,Bool}[true, false],
    )

    cursor = DBInterface.execute(conn, "SELECT * FROM foo")
    @test eltype(cursor) == Firebird.Row
    @test Tables.istable(cursor)
    @test Tables.rowaccess(cursor)
    @test Tables.rows(cursor) === cursor
    @test Tables.schema(cursor) ==
          Tables.Schema(propertynames(expected), eltype.(collect(expected)))
    @test Base.IteratorSize(typeof(cursor)) == Base.HasLength()
    @test length(cursor) == 2

    row = first(cursor)
    @test Base.IndexStyle(typeof(row)) == Base.IndexLinear()
    @test length(row) == length(expected)
    @test propertynames(row) == collect(propertynames(expected))
    for (i, prop) in enumerate(propertynames(row))
        @test getproperty(row, prop) == row[prop] == row[i] == expected[prop][1]
    end

    res = DBInterface.execute(conn, raw"SELECT * FROM foo where a=?", (1,)) |> columntable
    @test length(res[1]) == 1

    # as a prepared statement
    stmt = DBInterface.prepare(conn, raw"SELECT * FROM foo")
    cursor = DBInterface.execute(stmt)
    @test eltype(cursor) == Firebird.Row
    @test Tables.istable(cursor)
    @test Tables.rowaccess(cursor)
    @test Tables.rows(cursor) === cursor
    @test Tables.schema(cursor) ==
          Tables.Schema(propertynames(expected), eltype.(collect(expected)))
    @test Base.IteratorSize(typeof(cursor)) == Base.HasLength()
    @test length(cursor) == 2

    row = first(cursor)
    @test Base.IndexStyle(typeof(row)) == Base.IndexLinear()
    @test length(row) == length(expected)
    @test propertynames(row) == collect(propertynames(expected))
    for (i, prop) in enumerate(propertynames(row))
        @test getproperty(row, prop) == row[prop] == row[i] == expected[prop][1]
    end

    res = DBInterface.execute(stmt) |> columntable
    @test length(res) == 11
    @test length(res[1]) == 2
    @test isequal(res, expected)

    stmt = DBInterface.prepare(conn, raw"SELECT * FROM foo where a=?")
    cursor = DBInterface.execute(stmt, (1,))
    row = first(cursor)
    @test length(row) == length(expected)
    res = DBInterface.execute(stmt, (1,)) |> columntable
    @test length(res[1]) == 1

    DBInterface.close!(stmt)

    res = DBInterface.execute(conn, raw"SELECT * FROM bar") |> columntable
    @test length(res) == 26

    DBInterface.close!(conn)
    @test !isopen(conn)
end

@testset "timezone" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
        timezone = "Asia/Tokyo",
    )

    cursor = DBInterface.execute(
        conn,
        raw"SELECT rdb$get_context('SYSTEM', 'ENGINE_VERSION') version from rdb$database",
    )
    row = first(cursor)
    major_version = parse(Int, split(row.VERSION, ".")[1])
    if major_version < 4
        DBInterface.close!(conn)
        return
    end

    DBInterface.execute(
        conn,
        raw"""
      CREATE TABLE tz_test (
          id INTEGER NOT NULL,
          t TIME WITH TIME ZONE DEFAULT '12:34:56' NOT NULL,
          ts TIMESTAMP WITH TIME ZONE DEFAULT '1967-08-11 23:45:01' NOT NULL,
          PRIMARY KEY (id)
      )""",
    )

    DBInterface.execute(conn, raw"insert into tz_test (id) values (1)")
    zdt_input = ZonedDateTime(1967, 8, 11, 23, 45, 1, tz"Asia/Seoul")
    stmt = DBInterface.prepare(
        conn,
        raw"insert into tz_test (id, t, ts) values (2, '12:34:56 Asia/Seoul', ?)",
    )
    DBInterface.execute(stmt, (zdt_input,))

    DBInterface.execute(
        conn,
        raw"insert into tz_test (id, t, ts) values (3, '03:34:56 UTC', '1967-08-11 14:45:01.0000 UTC')",
    )

    expected = (
        ID = Int32[1, 2, 3],
        T = TimeZones.ZonedDateTime[
            TimeZones.ZonedDateTime(0, 1, 1, 12, 53, 55, tz"Asia/Tokyo"),
            TimeZones.ZonedDateTime(0, 1, 1, 12, 2, 48, tz"Asia/Seoul"),
            TimeZones.ZonedDateTime(0, 1, 1, 3, 34, 56, tz"UTC"),
        ],
        TS = TimeZones.ZonedDateTime[
            TimeZones.ZonedDateTime(1967, 8, 11, 23, 45, 1, tz"Asia/Tokyo"),
            TimeZones.ZonedDateTime(1967, 8, 11, 23, 45, 1, tz"Asia/Seoul"),
            TimeZones.ZonedDateTime(1967, 8, 11, 14, 45, 1, tz"UTC"),
        ],
    )

    cursor = DBInterface.execute(conn, "select * from tz_test")
    @test eltype(cursor) == Firebird.Row
    @test Tables.istable(cursor)
    @test Tables.rowaccess(cursor)
    @test Tables.rows(cursor) === cursor
    @test Tables.schema(cursor) ==
          Tables.Schema(propertynames(expected), eltype.(collect(expected)))
    @test Base.IteratorSize(typeof(cursor)) == Base.HasLength()
    @test length(cursor) == 3

    DBInterface.close!(conn)
end

@testset "decfloat" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
    )

    cursor = DBInterface.execute(
        conn,
        raw"SELECT rdb$get_context('SYSTEM', 'ENGINE_VERSION') version from rdb$database",
    )
    row = first(cursor)
    major_version = parse(Int, split(row.VERSION, ".")[1])
    if major_version < 4
        DBInterface.close!(conn)
        return
    end

    DBInterface.execute(
        conn,
        raw"""
      CREATE TABLE decfloat_test (
          id INTEGER NOT NULL,
          d16 DECFLOAT(16) DEFAULT 1.5,
          d34 DECFLOAT(34) DEFAULT -2.5,
          PRIMARY KEY (id)
      )""",
    )
    DBInterface.execute(
        conn,
        raw"insert into decfloat_test (id, d16, d34) values (1, 123.45, -987.654321)",
    )

    expected = (
        ID = Int32[1],
        D16 = Union{Missing,Decimal}[parse(Decimal, "123.45")],
        D34 = Union{Missing,Decimal}[parse(Decimal, "-987.654321")],
    )

    cursor = DBInterface.execute(conn, raw"SELECT * FROM decfloat_test")
    @test Tables.schema(cursor) ==
          Tables.Schema(propertynames(expected), eltype.(collect(expected)))
    @test length(cursor) == 1
    row = first(cursor)
    @test row.ID == 1
    @test row.D16 == parse(Decimal, "123.45")
    @test row.D34 == parse(Decimal, "-987.654321")

    DBInterface.close!(conn)
end

@testset "srp" begin
    user = "SYSDBA"
    password = "masterkey"

    keyA, keya = Firebird.get_client_seed()
    salt = Firebird.get_salt()
    v = Firebird.get_verifier(user, password, salt)
    keyB, keyb = Firebird.get_server_seed(v)
    server_key = Firebird.get_server_session(user, password, salt, keyA, keyB, keyb)
    _, client_key = Firebird.get_client_proof(user, password, salt, keyA, keyB, keya, "Srp")
    @test server_key == client_key

    _, client_key =
        Firebird.get_client_proof(user, password, salt, keyA, keyB, keya, "Srp256")
    @test server_key == client_key

    keyA, keya = Firebird.get_client_seed(DEBUG_PRIVATE_KEY)
    salt = DEBUG_SALT
    v = Firebird.get_verifier(user, password, salt)
    keyB, keyb = Firebird.get_server_seed(v, DEBUG_PRIVATE_KEY)
    server_key = Firebird.get_server_session(user, password, salt, keyA, keyB, keyb)
    keyM, client_key =
        Firebird.get_client_proof(user, password, salt, keyA, keyB, keya, "Srp")
    @test server_key == client_key
    @test keyM == hex2bytes("8c12324bb6e9e683a3ee62e13905b95d69f028a9")

    keyM, client_key =
        Firebird.get_client_proof(user, password, salt, keyA, keyB, keya, "Srp256")
    @test server_key == client_key
    @test keyM ==
          hex2bytes("4675c18056c04b00cc2b991662324c22c6f08bb90beb3677416b03469a770308")
end

@testset "decfloat_unit" begin
    # DPD decoding
    @test Firebird.dpd_to_int(UInt(0b0000000000)) == 0
    @test Firebird.dpd_to_int(UInt(0b1001111011)) == 497
    @test Firebird.dpd_to_int(UInt(0b1111111111)) == 999

    # decimal64 zero
    @test Firebird.decimal64_to_decimal(hex2bytes("2238000000000000")) == Decimal(0)
    # decimal128 zero
    @test Firebird.decimal128_to_decimal(hex2bytes("22380000000000000000000000000000")) == Decimal(0)

    # NaN/Infinity are not supported by Decimals.jl
    @test_throws DomainError Firebird.decimal64_to_decimal(hex2bytes("7c00000000000000"))
    @test_throws DomainError Firebird.decimal128_to_decimal(hex2bytes("7c000000000000000000000000000000"))
end

@testset "arc4" begin
    session_key = Vector{UInt8}("a key")
    src = Vector{UInt8}("plain text")

    a1 = Firebird.Arc4(session_key)
    enc = Firebird.translate(a1, src)
    @test enc == UInt8[0x4b, 0x4b, 0xdc, 0x65, 0x02, 0xb3, 0x08, 0x17, 0x48, 0x82]
    a2 = Firebird.Arc4(session_key)
    plain = Firebird.translate(a2, enc)
    @test plain == src
end

@testset "wire crypt negotiation" begin
    dual_key_data = vcat(
        UInt8[0, 9], Vector{UInt8}("Symmetric"),
        UInt8[1, 8], Vector{UInt8}("ChaCha64"),
        UInt8[3, 17], Vector{UInt8}("ChaCha64\0nonce123"),
        UInt8[4, 4, 2, 0, 0, 0],
    )
    @test Firebird.parse_wire_crypt(dual_key_data) ==
          ("ChaCha64", Vector{UInt8}("nonce123"), 2)

    legacy_dual_key_data = vcat(
        UInt8[0, 9], Vector{UInt8}("Symmetric"),
        UInt8[1, 4], Vector{UInt8}("Arc4"),
        UInt8[4, 4, 1, 0, 0, 0],
    )
    plugin, nonce, version = Firebird.parse_wire_crypt(legacy_dual_key_data)
    @test (plugin, nonce, version) == ("Arc4", UInt8[], 2)

    legacy_shared_key_data = vcat(
        UInt8[0, 9], Vector{UInt8}("Symmetric"),
        UInt8[1, 4], Vector{UInt8}("Arc4"),
    )
    plugin, nonce, version = Firebird.parse_wire_crypt(legacy_shared_key_data)
    @test (plugin, nonce, version) == ("Arc4", UInt8[], 1)

    session_key = collect(UInt8, 0:15)
    read_key, write_key = Firebird.derive_wire_crypt_keys(session_key, true)
    @test bytes2hex(read_key) ==
          "a8a3a36e6502d6298e9f10873dff0145" *
          "1f55c07f50f964d5b81c2dde4909d1bf"
    @test bytes2hex(write_key) ==
          "436507c240a7d4bc9cc2108bbd1d5ab2" *
          "e1e915405e182abab8aa2629f964e296"
    @test Firebird.derive_wire_crypt_keys(session_key, false) ==
          (session_key, session_key)
end

@testset "chacha20" begin
    session_key =
        hex2bytes("23AD52B15FA7EBDC4672D72289253D95DC9A4324FC369F593FDCC7733AD77617")
    nonce = hex2bytes("000000005A5F6C13C1F12653")
    enc = hex2bytes("6bd00ba222523f58de196fb471eea08d9fff95b5bbe6123dd3a8b9026ac0fa84")
    chacha = Firebird.ChaCha20(session_key, nonce, Int32(0))
    @test Firebird.translate(chacha, enc) == b"TMCTF{Whose_garden_is_internet?}"

    src = Vector{UInt8}("plain text")
    chacha1 = Firebird.ChaCha20(session_key, nonce, Int32(123))
    enc = Firebird.translate(chacha1, src)
    @test enc == UInt8[0x39, 0xdf, 0x7f, 0xdf, 0xcd, 0xd6, 0x6c, 0x56, 0xe7, 0x62]
    chacha2 = Firebird.ChaCha20(session_key, nonce, Int32(123))
    plain = Firebird.translate(chacha2, enc)
    @test plain == src

    nonce64 = hex2bytes("000000005A5F6C13")
    chacha64_1 = Firebird.ChaCha20(session_key, nonce64, Int32(0))
    encrypted64 = Firebird.translate(chacha64_1, src)
    @test bytes2hex(encrypted64) == "717b44c4a0e5941155cb"
    chacha64_2 = Firebird.ChaCha20(session_key, nonce64, Int32(0))
    @test Firebird.translate(chacha64_2, encrypted64) == src
end

@testset "issue3" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
    )
    DBInterface.execute(conn, raw"CREATE TABLE issue3 (dt TIMESTAMP)")
    DBInterface.execute(conn, raw"insert into issue3 (dt) values ('2014-04-13 11:21:22')")

    cursor = DBInterface.execute(conn, raw"SELECT dt from issue3")
    @test first(cursor)[1] == Dates.DateTime("2014-04-13T11:21:22")

    DBInterface.close!(conn)
end

# Verifies that when a server-side error occurs on a subsequent fetch (after at
# least one row has been returned successfully), the actual Firebird error message
# is propagated instead of an opaque internal error.
@testset "issue264" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
    )
    DBInterface.execute(conn, raw"CREATE EXCEPTION EX_ISSUE264 'issue264 error message'")
    # Selectable procedure: returns one row successfully, then raises an exception.
    # Firebird sends op_response (the exception) directly after the row data
    # without a separate count=0 op_fetch_response trailer.
    DBInterface.execute(conn, raw"""
        CREATE PROCEDURE PROC_ISSUE264
        RETURNS (N INTEGER)
        AS
        BEGIN
          N = 1;
          SUSPEND;
          EXCEPTION EX_ISSUE264 'issue264 error message';
        END""")

    err = nothing
    try
        DBInterface.execute(conn, raw"SELECT * FROM PROC_ISSUE264")
    catch e
        err = e
    end
    @test err !== nothing
    @test occursin("issue264 error message", err.msg)

    DBInterface.close!(conn)
end

@testset "unknown_error_code" begin
    # Feed a status vector through a local socket: an error code missing from
    # errmsgs.jl followed by a known one with a string argument.
    port, server = listenany(ip"127.0.0.1", 30000)
    wp = Firebird.WireProtocol("127.0.0.1", "", "", UInt16(port))
    peer = accept(server)
    u32(x) = reinterpret(UInt8, [hton(UInt32(x))])
    write(
        peer,
        vcat(
            u32(Firebird.isc_arg_gds), u32(335599999),
            u32(Firebird.isc_arg_gds), u32(335544323),
            u32(Firebird.isc_arg_string), u32(7), Vector{UInt8}("foo.fdb\0"),
            u32(Firebird.isc_arg_end),
        ),
    )

    gds_codes, sql_code, message = Firebird.parse_status_vector(wp)
    @test gds_codes == [335599999, 335544323]
    @test sql_code == 0
    @test message ==
          raw"""unknown ISC error code 335599999\nfile foo.fdb is not a valid database\n"""

    close(peer)
    close(server)
    Firebird.close!(wp.chan)
end

@testset "issue5" begin
    user = if haskey(ENV, "ISC_USER")
        ENV["ISC_USER"]
    else
        "sysdba"
    end
    password = if haskey(ENV, "ISC_PASSWORD")
        ENV["ISC_PASSWORD"]
    else
        "masterkey"
    end

    conn = DBInterface.connect(
        Firebird.Connection,
        "localhost",
        user,
        password,
        TEST_DB_NAME;
        create_new = true,
    )
    DBInterface.execute(
        conn,
        raw"""
        CREATE TABLE issue5_t1 (
            id INTEGER NOT NULL PRIMARY KEY,
            step_id INTEGER,
            entry_date TIMESTAMP
        )""",
    )
    DBInterface.execute(
        conn,
        raw"""
        CREATE TABLE issue5_t2 (
            id INTEGER NOT NULL PRIMARY KEY,
            t1_id INTEGER,
            name VARCHAR(50)
        )""",
    )
    DBInterface.execute(
        conn,
        raw"INSERT INTO issue5_t1 (id, step_id, entry_date) VALUES (1, -1, '2023-12-28 12:00:00')",
    )
    DBInterface.execute(
        conn,
        raw"INSERT INTO issue5_t1 (id, step_id, entry_date) VALUES (2, 1, '2023-12-29 12:00:00')",
    )
    DBInterface.execute(
        conn,
        raw"INSERT INTO issue5_t2 (id, t1_id, name) VALUES (1, 1, 'item1')",
    )
    DBInterface.execute(
        conn,
        raw"INSERT INTO issue5_t2 (id, t1_id, name) VALUES (2, 2, 'item2')",
    )

    cursor = DBInterface.execute(
        conn,
        raw"""
        SELECT
            t1.id,
            t2.name,
            CASE WHEN t1.step_id = -1 THEN t1.entry_date ELSE NULL END AS rejected_ts
        FROM issue5_t1 t1
        LEFT JOIN issue5_t2 t2 ON t1.id = t2.t1_id
        ORDER BY t1.id
        """,
    )
    rows = collect(cursor)
    @test length(rows) == 2
    @test rows[1].ID == 1
    @test rows[1].NAME == "item1"
    @test rows[1].REJECTED_TS == Dates.DateTime("2023-12-28T12:00:00")
    @test rows[2].ID == 2
    @test rows[2].NAME == "item2"
    @test ismissing(rows[2].REJECTED_TS)

    DBInterface.close!(conn)
end
