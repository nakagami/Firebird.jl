################################################################################
# MIT License
#
# Copyright (c) 2021 Hajime Nakagami<nakagami@gmail.com>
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


mutable struct Connection <: DBInterface.Connection
    wp::Firebird.WireProtocol
    transaction::Transaction
    wire_crypt_version::Int

    function Connection(
        host::String,
        username::String,
        password::String,
        db_name::String,
        opts::Dict,
    )
        username = uppercase(username)
        port = UInt16(haskey(opts, :port) ? opts[:port] : 3050)
        wire_crypt = Bool(haskey(opts, :wire_crypt) ? opts[:wire_crypt] : true)
        create_new = Bool(haskey(opts, :create_new) ? opts[:create_new] : false)
        page_size = Int32(haskey(opts, :page_size) ? opts[:page_size] : 4096)
        timezone = haskey(opts, :timezone) ? opts[:timezone] : ""

        wp = WireProtocol(host, username, password, port)
        client_public, client_secret = get_client_seed()
        _op_connect(wp, db_name, username, password, wire_crypt, client_public)
        parse_connect_response(
            wp,
            username,
            password,
            wire_crypt,
            client_public,
            client_secret,
        )
        if create_new
            _op_create(wp, db_name, username, password, timezone, page_size)
        else
            _op_attach(wp, db_name, username, password, timezone)
        end
        db_handle, _, _ = _op_response(wp)
        if db_handle < 0
            throw(DomainError("connection error"))
        end
        wp.db_handle = db_handle
        transaction = Transaction(wp)
        conn = new(wp, transaction, wp.wire_crypt_version)
    end

end

function isopen(conn::Connection)::Bool
    isopen(conn.wp.chan)
end

"""
    DBInterface.connect(Firebird.Connection, host::String, user::String, passwd::String; db::String, db_name::String)

Connect to a Firebird database
"""
DBInterface.connect(
    ::Type{Connection},
    host::String,
    user::String,
    password::String,
    db_name::String;
    kwargs...,
) = Connection(host, user, password, db_name, Dict(kwargs))

"""
    DBInterface.close!(Firebird.Connection)

Close a `Firebird.Connection` opened by `DBInterface.connect`.
"""
function DBInterface.close!(conn::Connection)
    close!(conn.transaction)
    close!(conn.wp.chan)
end
