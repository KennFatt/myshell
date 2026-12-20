# Dev - objdump
alias obj-asm="$objdump_bin -S --disassemble \$1 > \$1_obj_asm.s"
alias src-asm="$gcc_bin -S \$1 -o _src_asm.s"

alias pi-mitm='HTTP_PROXY=http://127.0.0.1:8080 HTTPS_PROXY=http://127.0.0.1:8080 http_proxy=http://127.0.0.1:8080 https_proxy=http://127.0.0.1:8080 NODE_EXTRA_CA_CERTS=$HOME/.mitmproxy/mitmproxy-ca-cert.pem pi'
alias muse-mitm='HTTP_PROXY=http://127.0.0.1:8080 HTTPS_PROXY=http://127.0.0.1:8080 http_proxy=http://127.0.0.1:8080 https_proxy=http://127.0.0.1:8080 ALL_PROXY=http://127.0.0.1:8080 all_proxy=http://127.0.0.1:8080 SSL_CERT_FILE=$HOME/.mitmproxy/mitmproxy-ca-cert.pem TBH_CA_CERTIFICATES=$HOME/.mitmproxy/mitmproxy-ca-cert.pem NODE_EXTRA_CA_CERTS=$HOME/.mitmproxy/mitmproxy-ca-cert.pem muse'
alias agy-mitm='HTTP_PROXY=http://127.0.0.1:8080 HTTPS_PROXY=http://127.0.0.1:8080 http_proxy=http://127.0.0.1:8080 https_proxy=http://127.0.0.1:8080 ALL_PROXY=http://127.0.0.1:8080 all_proxy=http://127.0.0.1:8080 NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1 SSL_CERT_FILE=$HOME/.mitmproxy/mitmproxy-ca-cert.pem GRPC_DEFAULT_SSL_ROOTS_FILE_PATH=$HOME/.mitmproxy/mitmproxy-ca-cert.pem NODE_EXTRA_CA_CERTS=$HOME/.mitmproxy/mitmproxy-ca-cert.pem agy --no-server'
alias fj='fj --style minimal'

# Podman as docker
if [[ -f $podman_bin ]]; then
	alias docker="$podman_bin"
fi
if [[ -f $podman_compose_bin ]]; then
	alias docker-compose="$podman_compose_bin"
fi

# Android emulator
if [[ -d $ANDROID_HOME ]]; then
	alias android-device-list='emulator -list-avds'
	alias android-device-run='emulator -avd $1'
fi

if [ "$(uname)" = "Darwin" ]; then
	alias clipboard-to-json='pbpaste | json-to-block-comment'
fi
