SET SESSION sql_log_bin = 0;
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.length = __PASSWORD_MIN_LENGTH__;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;
SET PERSIST validate_password.special_char_count = __SPECIAL_COUNT__;
SET PERSIST validate_password.check_user_name = ON;
