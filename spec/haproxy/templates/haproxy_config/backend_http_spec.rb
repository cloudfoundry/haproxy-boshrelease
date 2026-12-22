# frozen_string_literal: true

require 'rspec'

describe 'config/haproxy.config backend http-routers' do
  let(:haproxy_conf) do
    parse_haproxy_config(template.render({ 'ha_proxy' => properties }))
  end

  let(:properties) { {} }
  let(:backend_http1) { haproxy_conf['backend http-routers-http1'] } # rubocop:disable RSpec/IndexedLet
  let(:backend_http2) { haproxy_conf['backend http-routers-http2'] } # rubocop:disable RSpec/IndexedLet

  it 'has the correct mode' do
    expect(backend_http1).to include('mode http')
  end

  it 'uses round-robin load balancing' do
    expect(backend_http1).to include('balance roundrobin')
  end

  context 'when ha_proxy.compress_types are provided' do
    let(:properties) { { 'compress_types' => 'text/html text/plain text/css' } }

    it 'configures the compression type and algorithm' do
      expect(backend_http1).to include('compression algo gzip')
      expect(backend_http1).to include('compression type text/html text/plain text/css')
    end
  end

  context 'when ha_proxy.backend_config is provided' do
    let(:properties) do
      {
        'backend_config' => 'custom backend config'
      }
    end

    it 'includes the config' do
      expect(backend_http1).to include('custom backend config')
    end
  end

  context 'when ha_proxy.backend_config_targeted is h1' do
    let(:properties) do
      {
        'backend_config_targeted' => {
          'http-routers-http1' => 'http-reuse aggressive'
        }
      }
    end

    it 'includes the config' do
      expect(backend_http1).to include('http-reuse aggressive')
    end
  end

  context 'when ha_proxy.backend_config_targeted is h2' do
    let(:properties) do
      {
        'enable_http2' => true,
        'backend_ssl' => 'verify',
        'backend_config_targeted' => {
          'http-routers-http2' => 'http-reuse safe'
        }
      }
    end

    it 'includes the config' do
      expect(backend_http2).to include('http-reuse safe')
    end
  end

  context 'when ha_proxy.backend_config_targeted is h1 and h2' do
    let(:properties) do
      {
        'enable_http2' => true,
        'backend_ssl' => 'verify',
        'disable_backend_http2_websockets' => true,
        'backend_config_targeted' => {
          'http-routers-http1' => 'http-reuse aggressive',
          'http-routers-http2' => 'http-reuse safe'
        }
      }
    end

    it 'includes the config' do
      expect(backend_http1).to include('http-reuse aggressive')
      expect(backend_http2).to include('http-reuse safe')
    end
  end

  context 'when ha_proxy.custom_http_error_files is provided' do
    let(:properties) do
      {
        'custom_http_error_files' => {
          '503' => '<html><body><h1>503 Service Unavailable</h1></body></html>'
        }
      }
    end

    it 'includes the errorfiles' do
      expect(backend_http1).to include('errorfile 503 /var/vcap/jobs/haproxy/errorfiles/custom503.http')
    end
  end

  context 'when ha_proxy.backend_use_http_health is true' do
    let(:properties) do
      {
        'backend_use_http_health' => true,
        'backend_servers' => ['10.0.0.1', '10.0.0.2']
      }
    end

    it 'configures the healthcheck' do
      expect(backend_http1).to include('option httpchk GET /health')
    end

    it 'adds the healthcheck to the server config' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000 port 8080 fall 3 rise 2')
      expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000 port 8080 fall 3 rise 2')
    end

    context 'when backend_http_health_uri is provided' do
      let(:properties) do
        {
          'backend_use_http_health' => true,
          'backend_http_health_uri' => '1.2.3.5/health',
          'backend_servers' => ['10.0.0.1', '10.0.0.2']
        }
      end

      it 'configures the healthcheck' do
        expect(backend_http1).to include('option httpchk GET 1.2.3.5/health')
      end

      it 'adds the healthcheck to the server config' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000 port 8080 fall 3 rise 2')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000 port 8080 fall 3 rise 2')
      end
    end

    context 'when backend_http_health_port is provided' do
      let(:properties) do
        {
          'backend_use_http_health' => true,
          'backend_http_health_port' => 8081,
          'backend_servers' => ['10.0.0.1', '10.0.0.2']
        }
      end

      it 'configures the healthcheck' do
        expect(backend_http1).to include('option httpchk GET /health')
      end

      it 'adds the healthcheck to the server config' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000 port 8081 fall 3 rise 2')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000 port 8081 fall 3 rise 2')
      end
    end

    context 'when backend_health_fall is provided' do
      let(:properties) do
        {
          'backend_use_http_health' => true,
          'backend_servers' => ['10.0.0.1', '10.0.0.2'],
          'backend_health_fall' => 42
        }
      end

      it 'configures the healthcheck' do
        expect(backend_http1).to include('option httpchk GET /health')
      end

      it 'configures the servers' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000 port 8080 fall 42 rise 2')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000 port 8080 fall 42 rise 2')
      end
    end

    context 'when backend_health_rise is provided' do
      let(:properties) do
        {
          'backend_use_http_health' => true,
          'backend_servers' => ['10.0.0.1', '10.0.0.2'],
          'backend_health_rise' => 99
        }
      end

      it 'configures the healthcheck' do
        expect(backend_http1).to include('option httpchk GET /health')
      end

      it 'configures the servers' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000 port 8080 fall 3 rise 99')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000 port 8080 fall 3 rise 99')
      end
    end

    context 'when tls health checks for backend are enabled' do
      let(:properties) do
        {
          'backend_use_http_health' => true,
          'backend_http_health_uri' => '1.2.3.5/health',
          'backend_servers' => ['10.0.0.1', '10.0.0.2'],
          'backend_https_check' => true
        }
      end

      it 'configures the healthcheck' do
        expect(backend_http1).to include('option httpchk GET 1.2.3.5/health')
      end

      it 'configures the servers' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check check-ssl inter 1000 port 8080 fall 3 rise 2')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check check-ssl inter 1000 port 8080 fall 3 rise 2')
      end
    end
  end

  context 'when backend servers are provided via ha_proxy.backend_servers' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2']
      }
    end

    it 'configures the servers' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000')
      expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000')
    end
  end

  context 'when ha_proxy.backend_crt is provided' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2'],
        'backend_crt' => 'backend_crt contents'
      }
    end

    it 'configures the server to use the provided certificate' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 crt /var/vcap/jobs/haproxy/config/backend-crt.pem check inter 1000')
      expect(backend_http1).to include('server node1 10.0.0.2:80 crt /var/vcap/jobs/haproxy/config/backend-crt.pem check inter 1000')
    end
  end

  context 'when ha_proxy.backend_ssl is verify' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2'],
        'backend_ssl' => 'verify'
      }
    end

    it 'configures the server to use ssl: verify and adds the alpn config' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
      expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
    end

    context 'when ha_proxy.backend_ssl_verifyhost is provided' do
      let(:properties) do
        {
          'backend_servers' => ['10.0.0.1', '10.0.0.2'],
          'backend_ssl' => 'verify',
          'backend_ssl_verifyhost' => 'backend.com'
        }
      end

      it 'configures the server to use ssl: verify with verifyhost for the provided host name and adds the alpn config' do
        expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem verifyhost backend.com alpn http/1.1')
        expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem verifyhost backend.com alpn http/1.1')
      end

      context 'when ha_proxy.backend_ssl is not verify' do
        let(:properties) do
          {
            'backend_servers' => ['10.0.0.1', '10.0.0.2'],
            'backend_ssl' => 'noverify',
            'backend_ssl_verifyhost' => 'backend.com'
          }
        end

        it 'aborts with a meaningful error message' do
          expect do
            backend_http1
          end.to raise_error(/Conflicting configuration: backend_ssl must be 'verify' to use backend_ssl_verifyhost/)
        end
      end
    end

    context 'when backend protocol-modifying properties are set' do
      [
        { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: false, expect_h1: true, expect_h2: false },
        { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: false, expect_h1: true, expect_h2: false },
        { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: false, expect_h1: false, expect_h2: true },
        { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: false, expect_h1: true, expect_h2: true },
        { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
        { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
        { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
        { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: true, expect_h1: true, expect_h2: true }

      ].each do |test_case|
        context "when disable_backend_http2_websockets is #{test_case[:disable_backend_http2_websockets]}, enable_http2 is #{test_case[:enable_http2]}, and backend_match_http_protocol is #{test_case[:backend_match_http_protocol]}" do
          let(:properties) do
            {
              'backend_servers' => ['10.0.0.1', '10.0.0.2'],
              'backend_ssl' => 'verify',
              'disable_backend_http2_websockets' => test_case[:disable_backend_http2_websockets],
              'enable_http2' => test_case[:enable_http2],
              'backend_match_http_protocol' => test_case[:backend_match_http_protocol]
            }
          end

          if test_case[:expect_h1]
            it 'creates an HTTP1.1 backend' do
              expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
              expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
            end
          else
            it 'does not create an HTTP1.1 backend' do
              expect(backend_http1).to be_nil
            end
          end

          if test_case[:expect_h2]
            it 'creates an HTTP2 backend' do
              expect(backend_http2).to include('server node0 10.0.0.1:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn h2,http/1.1')
              expect(backend_http2).to include('server node1 10.0.0.2:80 check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn h2,http/1.1')
            end
          else
            it 'does not create an HTTP2 backend' do
              expect(backend_http2).to be_nil
            end
          end
        end
      end
    end
  end

  context 'when ha_proxy.backend_ssl is noverify' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2'],
        'backend_ssl' => 'noverify'
      }
    end

    it 'configures the server to use ssl: verify none' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000  ssl verify none alpn http/1.1')
      expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000  ssl verify none alpn http/1.1')
    end
  end

  context 'when ha_proxy.backend_ssl is off' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2'],
        'backend_ssl' => 'off'
      }
    end

    it 'configures the server to not use ssl' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000')
      expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000')
    end

    context 'when backend protocol-modifying properties are set' do
      [
        { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: false },
        { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: false },
        { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: false },
        { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: false },
        { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: true },
        { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: true },
        { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: true },
        { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: true }
      ].each do |test_case|
        context "when disable_backend_http2_websockets is #{test_case[:disable_backend_http2_websockets]}, enable_http2 is #{test_case[:enable_http2]}, and backend_match_http_protocol is #{test_case[:backend_match_http_protocol]}" do
          let(:properties) do
            {
              'backend_servers' => ['10.0.0.1', '10.0.0.2'],
              'backend_ssl' => 'off',
              'disable_backend_http2_websockets' => test_case[:disable_backend_http2_websockets],
              'enable_http2' => test_case[:enable_http2],
              'backend_match_http_protocol' => test_case[:backend_match_http_protocol]
            }
          end

          it 'does not include ALPN configuration' do
            expect(backend_http1).to include('server node0 10.0.0.1:80 check inter 1000')
            expect(backend_http1).to include('server node1 10.0.0.2:80 check inter 1000')
          end

          it 'does not create an HTTP2 backend' do
            expect(backend_http2).to be_nil
          end
        end
      end
    end
  end

  context 'when ha_proxy.backend_port is provided' do
    let(:properties) do
      {
        'backend_servers' => ['10.0.0.1', '10.0.0.2'],
        'backend_port' => 7000
      }
    end

    it 'overrides the default port' do
      expect(backend_http1).to include('server node0 10.0.0.1:7000 check inter 1000')
      expect(backend_http1).to include('server node1 10.0.0.2:7000 check inter 1000')
    end
  end

  context 'when ha_proxy.resolvers are provided' do
    let(:properties) do
      {
        'resolvers' => [{ 'public' => '1.1.1.1' }],
        'backend_servers' => ['10.0.0.1', '10.0.0.2']
      }
    end

    it 'sets the resolver on the server configuration' do
      expect(backend_http1).to include('server node0 10.0.0.1:80 resolvers default check inter 1000')
      expect(backend_http1).to include('server node1 10.0.0.2:80 resolvers default check inter 1000')
    end
  end

  context 'when the backend configuration is provided via the http_backend link' do
    let(:http_backend_link) do
      Bosh::Template::Test::Link.new(
        name: 'http_backend',
        instances: [
          # will appear in same AZ
          Bosh::Template::Test::LinkInstance.new(address: 'backend.az1.internal', az: 'az1'),

          # will appear in another AZ
          Bosh::Template::Test::LinkInstance.new(address: 'backend.az2.internal', az: 'az2')
        ]
      )
    end

    let(:haproxy_conf) do
      parse_haproxy_config(template.render({ 'ha_proxy' => properties }, consumes: [http_backend_link]))
    end

    it 'correctly configures the servers' do
      expect(backend_http1).to include('server node0 backend.az1.internal:80 check inter 1000')
      expect(backend_http1).to include('server node1 backend.az2.internal:80 check inter 1000')
    end

    context 'when ha_proxy.backend_prefer_local_az is true' do
      let(:properties) do
        { 'backend_prefer_local_az' => true }
      end

      it 'configures servers in other azs as backup servers' do
        expect(backend_http1).to include('server node0 backend.az1.internal:80 check inter 1000')
        expect(backend_http1).to include('server node1 backend.az2.internal:80 check inter 1000   backup')
      end
    end
  end

  context 'when ha_proxy.backend_server_template is enabled' do
    let(:properties) do
      {
        'resolvers' => [{ 'public' => '1.1.1.1' }],
        'backend_server_template' => {
          'enabled' => true,
          'count' => 3,
          'templates' => [
            { 'prefix' => 'node', 'fqdn' => 'backend.template.internal' }
          ]
        }
      }
    end

    it 'omits init-addr when it is not configured' do
      expect(backend_http1.join("\n")).not_to include('init-addr')
    end

    context 'when ha_proxy.backend_server_template.init_addr is provided' do
      let(:properties) do
        parent_properties = super()
        parent_properties.merge({
          'enable_http2' => true,
          'backend_ssl' => 'noverify',
          'disable_backend_http2_websockets' => true,
          'backend_prefer_local_az' => true,
          'backend_server_template' => parent_properties.fetch('backend_server_template').merge({
            'init_addr' => 'none',
            'templates' => [
              { 'prefix' => 'az1-node', 'az' => 'az1', 'fqdn' => 'backend.az1.internal' },
              { 'prefix' => 'az2-node', 'az' => 'az2', 'fqdn' => 'backend.az2.internal' }
            ]
          })
        })
      end

      it 'adds init-addr to every template for both HTTP versions and preserves backup flags' do
        { 'h1' => backend_http1, 'h2' => backend_http2 }.each do |version, backend|
          server_lines = backend.grep(/^server-template /)
          expect(server_lines).to contain_exactly(
            start_with("server-template #{version}-az1-node ").and(end_with(' init-addr none')),
            start_with("server-template #{version}-az2-node ").and(end_with(' init-addr none backup'))
          )
        end
      end
    end

    context 'when server templates specify availability zones' do
      let(:server_templates) do
        [
          { 'prefix' => 'az1-node', 'az' => 'az1', 'fqdn' => 'backend.az1.internal' },
          { 'prefix' => 'az2-node', 'az' => 'az2', 'fqdn' => 'backend.az2.internal' },
          { 'prefix' => 'unlabelled-node', 'fqdn' => 'backend.internal' }
        ]
      end

      let(:properties) do
        parent_properties = super()
        parent_properties.merge({
          'backend_server_template' => parent_properties.fetch('backend_server_template').merge({ 'templates' => server_templates })
        })
      end

      it 'keeps all templates primary when local-AZ preference is disabled' do
        server_lines = backend_http1.grep(/^server-template /)
        expect(server_lines.size).to eq(3)
        expect(server_lines.grep(/\bbackup$/)).to be_empty
      end

      context 'when ha_proxy.backend_prefer_local_az is true' do
        let(:properties) { super().merge({ 'backend_prefer_local_az' => true }) }

        it 'makes remote and unlabelled templates backups while keeping the local template primary' do
          expect(backend_http1).to include(
            'server-template h1-az1-node 3 backend.az1.internal:80 resolvers default check inter 1000',
            'server-template h1-az2-node 3 backend.az2.internal:80 resolvers default check inter 1000   backup',
            'server-template h1-unlabelled-node 3 backend.internal:80 resolvers default check inter 1000   backup'
          )
          expect(haproxy_conf['defaults']).to include('option allbackups')
        end

        context 'when both HTTP backends are enabled' do
          let(:properties) do
            super().merge({
              'enable_http2' => true,
              'backend_ssl' => 'noverify',
              'disable_backend_http2_websockets' => true
            })
          end

          it 'applies local-AZ preference to both HTTP versions' do
            { 'h1' => backend_http1, 'h2' => backend_http2 }.each do |version, backend|
              server_lines = backend.grep(/^server-template /)
              expect(server_lines.size).to eq(3)
              expect(server_lines.grep(/\bbackup$/)).to contain_exactly(
                start_with("server-template #{version}-az2-node "),
                start_with("server-template #{version}-unlabelled-node ")
              )
            end
          end
        end

        context 'when no template is local' do
          let(:server_templates) { super().reject { |entry| entry['az'] == 'az1' } }

          it 'keeps all templates primary' do
            server_lines = backend_http1.grep(/^server-template /)
            expect(server_lines.size).to eq(2)
            expect(server_lines.grep(/\bbackup$/)).to be_empty
          end
        end

        context 'when no template specifies an availability zone' do
          let(:server_templates) do
            [{ 'prefix' => 'node', 'fqdn' => 'backend.template.internal' }]
          end

          it 'preserves existing template behavior' do
            expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000')
          end
        end
      end
    end

    context 'when http2 is enabled but disable_backend_http2_websockets is true' do
      let(:properties) do
        super().merge({
          'enable_http2' => true,
          'backend_ssl' => 'noverify',
          'disable_backend_http2_websockets' => true
        })
      end

      it 'configures the server-template directive correctly for h1 and h2' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify none alpn http/1.1')
        expect(backend_http2).to include('server-template h2-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify none alpn h2,http/1.1')
      end
    end

    context 'when ha_proxy.backend_use_http_health is true' do
      let(:properties) do
        super().merge({ 'backend_use_http_health' => true })
      end

      it 'adds the healthcheck to the server config' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000 port 8080 fall 3 rise 2')
      end

      context 'when backend_http_health_port is provided' do
        let(:properties) do
          super().merge({
            'backend_use_http_health' => true,
            'backend_http_health_port' => 8081
          })
        end

        it 'adds the healthcheck to the server config' do
          expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000 port 8081 fall 3 rise 2')
        end
      end

      context 'when backend_health_fall is provided' do
        let(:properties) do
          super().merge({
            'backend_use_http_health' => true,
            'backend_health_fall' => 42
          })
        end

        it 'configures the servers' do
          expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000 port 8080 fall 42 rise 2')
        end
      end

      context 'when backend_health_rise is provided' do
        let(:properties) do
          super().merge({
            'backend_use_http_health' => true,
            'backend_health_rise' => 99
          })
        end

        it 'configures the servers' do
          expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000 port 8080 fall 3 rise 99')
        end
      end

      context 'when tls health checks for backend are enabled' do
        let(:properties) do
          super().merge({
            'backend_use_http_health' => true,
            'backend_http_health_uri' => '1.2.3.5/health',
            'backend_https_check' => true
          })
        end

        it 'configures the servers' do
          expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check check-ssl inter 1000 port 8080 fall 3 rise 2')
        end
      end
    end

    context 'when ha_proxy.backend_crt is provided' do
      let(:properties) do
        super().merge({
          'backend_crt' => 'backend_crt contents'
        })
      end

      it 'configures the server to use the provided certificate' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default crt /var/vcap/jobs/haproxy/config/backend-crt.pem check inter 1000')
      end
    end

    context 'when ha_proxy.backend_ssl is verify' do
      let(:properties) do
        super().merge({
          'backend_ssl' => 'verify'
        })
      end

      it 'configures the server to use ssl: verify and adds the alpn config' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
      end

      context 'when ha_proxy.backend_ssl_verifyhost is provided' do
        let(:properties) do
          super().merge({
            'backend_ssl' => 'verify',
            'backend_ssl_verifyhost' => 'backend.com'
          })
        end

        it 'configures the server to use ssl: verify with verifyhost for the provided host name and adds the alpn config' do
          expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem verifyhost backend.com alpn http/1.1')
        end

        context 'when ha_proxy.backend_ssl is not verify' do
          let(:properties) do
            super().merge({
              'backend_ssl' => 'noverify',
              'backend_ssl_verifyhost' => 'backend.com'
            })
          end

          it 'aborts with a meaningful error message' do
            expect do
              backend_http1
            end.to raise_error(/Conflicting configuration: backend_ssl must be 'verify' to use backend_ssl_verifyhost/)
          end
        end
      end

      context 'when backend protocol-modifying properties are set' do
        [
          { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: false, expect_h1: true, expect_h2: false },
          { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: false, expect_h1: true, expect_h2: false },
          { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: false, expect_h1: false, expect_h2: true },
          { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: false, expect_h1: true, expect_h2: true },
          { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
          { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
          { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: true, expect_h1: true, expect_h2: true },
          { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: true, expect_h1: true, expect_h2: true }

        ].each do |test_case|
          context "when disable_backend_http2_websockets is #{test_case[:disable_backend_http2_websockets]}, enable_http2 is #{test_case[:enable_http2]}, and backend_match_http_protocol is #{test_case[:backend_match_http_protocol]}" do
            let(:properties) do
              super().merge({
                'backend_ssl' => 'verify',
                'disable_backend_http2_websockets' => test_case[:disable_backend_http2_websockets],
                'enable_http2' => test_case[:enable_http2],
                'backend_match_http_protocol' => test_case[:backend_match_http_protocol]
              })
            end

            if test_case[:expect_h1]
              it 'creates an HTTP1.1 backend' do
                expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn http/1.1')
              end
            else
              it 'does not create an HTTP1.1 backend' do
                expect(backend_http1).to be_nil
              end
            end

            if test_case[:expect_h2]
              it 'creates an HTTP2 backend' do
                expect(backend_http2).to include('server-template h2-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify required ca-file /var/vcap/jobs/haproxy/config/backend-ca-certs.pem alpn h2,http/1.1')
              end
            else
              it 'does not create an HTTP2 backend' do
                expect(backend_http2).to be_nil
              end
            end
          end
        end
      end
    end

    context 'when ha_proxy.backend_ssl is noverify' do
      let(:properties) do
        super().merge({
          'backend_ssl' => 'noverify'
        })
      end

      it 'configures the server to use ssl: verify none' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000  ssl verify none alpn http/1.1')
      end
    end

    context 'when ha_proxy.backend_ssl is off' do
      let(:properties) do
        super().merge({
          'backend_ssl' => 'off'
        })
      end

      it 'configures the server to not use ssl' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000')
      end

      context 'when backend protocol-modifying properties are set' do
        [
          { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: false },
          { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: false },
          { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: false },
          { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: false },
          { disable_backend_http2_websockets: false, enable_http2: true, backend_match_http_protocol: true },
          { disable_backend_http2_websockets: true, enable_http2: true, backend_match_http_protocol: true },
          { disable_backend_http2_websockets: false, enable_http2: false, backend_match_http_protocol: true },
          { disable_backend_http2_websockets: true, enable_http2: false, backend_match_http_protocol: true }
        ].each do |test_case|
          context "when disable_backend_http2_websockets is #{test_case[:disable_backend_http2_websockets]}, enable_http2 is #{test_case[:enable_http2]}, and backend_match_http_protocol is #{test_case[:backend_match_http_protocol]}" do
            let(:properties) do
              super().merge({
                'backend_ssl' => 'off',
                'disable_backend_http2_websockets' => test_case[:disable_backend_http2_websockets],
                'enable_http2' => test_case[:enable_http2],
                'backend_match_http_protocol' => test_case[:backend_match_http_protocol]
              })
            end

            it 'does not include ALPN configuration' do
              expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000')
            end

            it 'does not create an HTTP2 backend' do
              expect(backend_http2).to be_nil
            end
          end
        end
      end
    end

    context 'when ha_proxy.backend_port is provided' do
      let(:properties) do
        super().merge({
          'backend_port' => 7000
        })
      end

      it 'overrides the default port' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:7000 resolvers default check inter 1000')
      end
    end

    context 'when ha_proxy.resolvers are provided' do
      let(:properties) do
        super().merge({
          'resolvers' => [{ 'public' => '1.1.1.1' }],
          'dns_hold' => '15s',
          'dns_hold_other' => '20s',
          'dns_hold_refused' => '25s',
          'dns_hold_nx' => '1m',
          'dns_hold_timeout' => '35s',
          'dns_hold_obsolete' => '40s',
          'resolve_retry_timeout' => '2s',
          'resolve_retries' => 4,
          'resolve_accepted_payload_size' => 8192
        })
      end

      it 'sets the resolver on the server configuration' do
        expect(backend_http1).to include('server-template h1-node 3 backend.template.internal:80 resolvers default check inter 1000')
      end

      it 'configures the DNS hold times' do
        expect(haproxy_conf['resolvers default']).to include(
          'hold valid 15s',
          'hold other 20s',
          'hold refused 25s',
          'hold nx 1m',
          'hold timeout 35s',
          'hold obsolete 40s'
        )
      end

      it 'configures the DNS retries and accepted payload size' do
        expect(haproxy_conf['resolvers default']).to include(
          'timeout retry 2s',
          'resolve_retries 4',
          'accepted_payload_size 8192',
          'nameserver public 1.1.1.1:53'
        )
      end
    end
  end

  context 'when ha_proxy.resolvers is empty' do
    let(:properties) do
      {
        'resolvers' => [],
        'backend_server_template' => {
          'enabled' => true,
          'count' => 3,
          'templates' => [
            { 'prefix' => 'node', 'fqdn' => 'backend.template.internal' }
          ]
        }
      }
    end

    it 'aborts with a meaningful error message' do
      expect do
        backend_http1
      end.to raise_error('Conflicting configuration. Usage of server-template is enabled, but no resolvers provided')
    end
  end

  context 'when ha_proxy.backend_server_template.templates is empty' do
    let(:properties) do
      {
        'resolvers' => [{ 'public' => '1.1.1.1' }],
        'backend_server_template' => {
          'enabled' => true,
          'count' => 3,
          'templates' => []
        }
      }
    end

    it 'aborts with a meaningful error message' do
      expect do
        backend_http1
      end.to raise_error('Conflicting configuration. Usage of server-template is enabled, but no templates provided')
    end
  end

  context 'when ha_proxy.backend_server_template.count is missing' do
    let(:properties) do
      {
        'resolvers' => [{ 'public' => '1.1.1.1' }],
        'backend_server_template' => {
          'enabled' => true,
          'templates' => [
            { 'prefix' => 'node', 'fqdn' => 'backend.template.internal' }
          ]
        }
      }
    end

    it 'aborts with a meaningful error message' do
      expect do
        backend_http1
      end.to raise_error('Conflicting configuration. Usage of server-template requires a positive integer count')
    end

    [0, -1, '3'].each do |count|
      context "when count is #{count.inspect}" do
        let(:properties) do
          parent_properties = super()
          parent_properties.merge({
            'backend_server_template' => parent_properties.fetch('backend_server_template').merge({ 'count' => count })
          })
        end

        it 'aborts with a meaningful error message' do
          expect do
            backend_http1
          end.to raise_error('Conflicting configuration. Usage of server-template requires a positive integer count')
        end
      end
    end
  end
end
