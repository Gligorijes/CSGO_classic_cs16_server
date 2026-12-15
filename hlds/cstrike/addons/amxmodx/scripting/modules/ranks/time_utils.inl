// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_ranks — Time Utilities Module
// UNIX/timezone/leap-year helpers (extracted from monolith)

stock const yearSeconds[2] =
{
	31536000,	// Normal year
	31622400 	// Leap year
};

stock const monthSeconds[12] =
{
	2678400, // January   31
	2419200, // February  28
	2678400, // March     31
	2592000, // April     30
	2678400, // May       31
	2592000, // June      30
	2678400, // July      31
	2678400, // August    31
	2592000, // September 30
	2678400, // October	  31
	2592000, // November  30
	2678400  // December  31
};

enum timeZones
{
	UT_TIMEZONE_SERVER,
	UT_TIMEZONE_MIT,
	UT_TIMEZONE_HAST,
	UT_TIMEZONE_AKST,
	UT_TIMEZONE_AKDT,
	UT_TIMEZONE_PST,
	UT_TIMEZONE_PDT,
	UT_TIMEZONE_MST,
	UT_TIMEZONE_MDT,
	UT_TIMEZONE_CST,
	UT_TIMEZONE_CDT,
	UT_TIMEZONE_EST,
	UT_TIMEZONE_EDT,
	UT_TIMEZONE_PRT,
	UT_TIMEZONE_CNT,
	UT_TIMEZONE_AGT,
	UT_TIMEZONE_BET,
	UT_TIMEZONE_CAT,
	UT_TIMEZONE_UTC,
	UT_TIMEZONE_WET,
	UT_TIMEZONE_WEST,
	UT_TIMEZONE_CET,
	UT_TIMEZONE_CEST,
	UT_TIMEZONE_EET,
	UT_TIMEZONE_EEST,
	UT_TIMEZONE_ART,
	UT_TIMEZONE_EAT,
	UT_TIMEZONE_MET,
	UT_TIMEZONE_NET,
	UT_TIMEZONE_PLT,
	UT_TIMEZONE_IST,
	UT_TIMEZONE_BST,
	UT_TIMEZONE_ICT,
	UT_TIMEZONE_CTT,
	UT_TIMEZONE_AWST,
	UT_TIMEZONE_JST,
	UT_TIMEZONE_ACST,
	UT_TIMEZONE_AEST,
	UT_TIMEZONE_SST,
	UT_TIMEZONE_NZST,
	UT_TIMEZONE_NZDT
}

stock const timeZoneOffset[timeZones] =
{
	-1,
	-39600,
	-36000,
	-32400,
	-28800,
	-28800,
	-25200,
	-25200,
	-21600,
	-21600,
	-18000,
	-18000,
	-14400,
	-14400,
	-12600,
	-10800,
	-10800,
	-3600,
	0,
	0,
	3600,
	3600,
	7200,
	7200,
	10800,
	7200,
	10800,
	12600,
	14400,
	18000,
	19800,
	21600,
	25200,
	28800,
	28800,
	32400,
	34200,
	36000,
	39600,
	43200,
	46800
};

stock timeZones:timeZone;
stock const daySeconds = 86400;
stock const hourSeconds = 3600;
stock const minuteSeconds = 60;

/**
 * Converts UNIX timestamp to human-readable date/time components.
 * 
 * @param timestamp   UNIX timestamp
 * @param year        Output year
 * @param month       Output month (1-12)
 * @param day         Output day (1-31)
 * @param hour        Output hour (0-23)
 * @param minute      Output minute (0-59)
 * @param second      Output second (0-59)
 * @param zone        Timezone enum (default: UT_TIMEZONE_SERVER)
 */
stock unix_to_time(timestamp, &year, &month, &day, &hour, &minute, &second, timeZones:zone = UT_TIMEZONE_SERVER)
{
	if (zone != UT_TIMEZONE_SERVER && zone < timeZones) timestamp += timeZoneOffset[zone];

	new leapYear, daysInMonth, totalDays;

	year = 1970;
	totalDays = timestamp / daySeconds;

	while (totalDays >= (leapYear = is_leap_year(year) ? 366 : 365)) {
		totalDays -= leapYear;
		year++;
	}

	month = 1;
	while (month <= 12) {
		daysInMonth = get_days_in_month(month, year);
		if (totalDays < daysInMonth) break;
		totalDays -= daysInMonth;
		month++;
	}

	day = totalDays + 1;

	timestamp %= daySeconds;
	hour = timestamp / hourSeconds;
	timestamp %= hourSeconds;
	minute = timestamp / minuteSeconds;
	second = timestamp % minuteSeconds;
}

/**
 * Checks if a year is a leap year.
 */
stock bool:is_leap_year(year)
{
	return (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
}

/**
 * Returns days in month for given year (handles February leap year).
 */
stock get_days_in_month(month, year)
{
	if (month == 2) return is_leap_year(year) ? 29 : 28;
	if (month <= 7) return (month % 2 == 1) ? 31 : 30;
	return (month % 2 == 0) ? 31 : 30;
}

/**
 * Formats time as HH:MM:SS into buffer.
 */
stock format_time_hms(buffer[], len, hours, minutes, seconds)
{
	formatex(buffer, len, "%02d:%02d:%02d", hours, minutes, seconds);
}

/**
 * Formats date as DD.MM.YYYY into buffer.
 */
stock format_date_dmy(buffer[], len, day, month, year)
{
	formatex(buffer, len, "%02d.%02d.%04d", day, month, year);
}