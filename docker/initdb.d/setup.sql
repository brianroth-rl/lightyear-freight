-- The mysql image creates our user, but only with access to MYSQL_DATABASE.
-- Give it the test database as well.
GRANT ALL ON `lightyear\_%`.* TO 'lightyear'@'%';
FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS lightyear_test CHARACTER SET utf8mb4;
