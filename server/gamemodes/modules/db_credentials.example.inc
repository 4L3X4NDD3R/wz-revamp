// Copy to db_credentials.inc (same folder, ignored by git) and fill in the
// production values. Only the WZ_PROD build (server/scripts/deploy/deploy-ec2.sh)
// reads it; local builds use the docker-compose defaults in connection.pwn.
// Ask the owner for the real values; never commit them.
#define SQL_HOST "localhost"
#define SQL_USER "openmp"
#define SQL_PASS "CHANGE_ME"
#define SQL_DB   "wz_db"
