function need(c,   s) { s = size; if (c >= int(s*200/256)) { while (c >= int(s*200/256)) s *= 2 } else if (s > 8 && c < int(s*50/256)) { while (c < int(s*50/256)) s /= 2; if (s < 8) s = 8 } return s == size ? 0 : s }
function add() { c++; n = need(c); if (n) { size = n * m; return 1 } return 0 }
function rem() { c--; if (size > 8 && c < int(size*50/256)) { size /= 2; return 1 } return 0 }
BEGIN { m = 8; size = 8; c = 0; while (c < 131000) add(); printf "131000 names: %d slots\n", size
 r = 0; for (i = 0; i < 40; i++) r += add(); printf "40 creates: %d resizes, %d slots\n", r, size
 r = 0; for (i = 0; i < 40; i++) r += rem(); printf "40 deletes in a row: %d resizes, %d slots\n", r, size
 r = 0; for (i = 0; i < 71; i++) r += add(); printf "71 more names: %d resizes, %d slots\n", r, size
 size = 4194304; c = 131000; r = 0; q = 0; for (i = 0; i < 40; i++) { r += rem(); q += add(); q += add(); c-- } printf "40 deletes, each with new names in between: deletes %d, new names %d of 80 resized\n", r, q
 split("1000 5000 20000 60000 100000", k, " "); for (j = 1; j <= 5; j++) { size = 8; c = 0; while (c < k[j]) add(); for (i = 0; i < 40; i++) rem(); r = 0; for (i = 0; i < 131000 - k[j]; i++) r += add(); printf "healed at %d names, then filled to 131000: %d resizes\n", k[j], r } }
