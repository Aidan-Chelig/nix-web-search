{
  description = "Interactive nixpkgs package search using search.nixos.org";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";

  outputs = { nixpkgs, ... }:
    let
      lib = nixpkgs.lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = lib.genAttrs systems;
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          default = pkgs.writeShellApplication {
            name = "nix-web-search";
            runtimeInputs = with pkgs; [
              coreutils
              curl
              fzf
              gawk
              jq
            ];
            text = ''
              set -euo pipefail

              cleanup() {
                rm -f "''${results_file:-}" "''${preview_script:-}"
              }
              trap cleanup EXIT

              query="''${*:-}"
              if [ -z "$query" ]; then
                printf 'query: ' >&2
                IFS= read -r query
              fi

              [ -n "$query" ] || exit 1

              payload="$(
                jq -n --arg query "$query" '{
                  from: 0,
                  size: 50,
                  sort: [
                    {"_score":"desc"},
                    {"package_attr_name":"asc"},
                    {"package_pversion":"asc"}
                  ],
                  query: {
                    bool: {
                      filter: [
                        { term: { type: { value: "package" } } }
                      ],
                      must: [
                        {
                          dis_max: {
                            tie_breaker: 0.7,
                            queries: [
                              {
                                multi_match: {
                                  type: "cross_fields",
                                  query: $query,
                                  analyzer: "whitespace",
                                  auto_generate_synonyms_phrase_query: false,
                                  operator: "and",
                                  fields: [
                                    "package_attr_name^9",
                                    "package_attr_name.*^5.4",
                                    "package_programs^9",
                                    "package_programs.*^5.4",
                                    "package_pname^6",
                                    "package_pname.*^3.6",
                                    "package_description^1.3",
                                    "package_description.*^0.78",
                                    "package_longDescription^1",
                                    "package_longDescription.*^0.6",
                                    "flake_name^0.5",
                                    "flake_name.*^0.3"
                                  ]
                                }
                              },
                              {
                                wildcard: {
                                  package_attr_name: {
                                    value: ("*" + $query + "*"),
                                    case_insensitive: true
                                  }
                                }
                              }
                            ]
                          }
                        }
                      ]
                    }
                  }
                }'
              )"

              results="$(
                curl 'https://search.nixos.org/backend/latest-48-nixos-25.11/_search' \
                  --compressed \
                  -sS \
                  -X POST \
                  -H 'User-Agent: Mozilla/5.0' \
                  -H 'Accept: */*' \
                  -H 'Authorization: Basic YVdWU0FMWHBadjpYOGdQSG56TDUyd0ZFZWt1eHNmUTljU2g=' \
                  -H 'Content-Type: application/json' \
                  --data-raw "$payload"
              )"

              results_file="$(mktemp)"
              printf '%s' "$results" > "$results_file"

              preview_script="$(mktemp)"
              cat > "$preview_script" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

line="$1"
results_file="$2"
attr="$(printf '%s\n' "$line" | awk -F $'\t' '{print $1}')"

jq -r --arg attr "$attr" '
  .hits.hits[]
  | ._source
  | select(.package_attr_name == $attr)
  | "attr: \(.package_attr_name)\nversion: \(.package_pversion // "")\nprogram: \(.package_mainProgram // "-")\nhomepage: \((.package_homepage // [])[0] // "-")\nposition: \(.package_position // "-")\n\n\(.package_description // "")"
' "$results_file"
EOF
              chmod +x "$preview_script"

              selection="$(
                printf '%s' "$results" \
                  | jq -r '
                      .hits.hits[]
                      | ._source
                      | [
                          .package_attr_name,
                          (.package_pversion // ""),
                          (.package_description // "")
                        ]
                      | @tsv
                    ' \
                  | fzf \
                      --delimiter=$'\t' \
                      --with-nth=1,2,3 \
                      --prompt='nixpkgs> ' \
                      --no-sort \
                      --preview-window='right:70%:wrap' \
                      --preview "$preview_script {} $results_file"
              )"

              [ -n "$selection" ] || exit 1

              printf '%s\n' "$selection" | awk -F '\t' '{print $1}'
            '';
          };
        });
    };
}
