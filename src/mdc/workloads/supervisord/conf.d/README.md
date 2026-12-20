# supervisord の設定（このリポジトリのサービス）

ベースの supervisord は、次の順に設定を重ねて読みます。

1. `/etc/supervisor/features.d/*.conf`：Feature が入れたサービス（code-server など）
2. このディレクトリの `*.conf`：このリポジトリだけのサービス


`workloads/supervisord/project.conf` を置くと、ベースは Feature の設定を読まずにその1ファイルだけを使います（以前の形）。新しく始めるときは置かないでください。
