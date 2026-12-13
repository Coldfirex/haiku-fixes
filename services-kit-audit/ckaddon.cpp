// Test add-on with only the Services Kit CookieTest
// (src/tests/kits/net/service), for build-ck.sh.
#include <TestSuite.h>
#include <TestSuiteAddon.h>

#include "CookieTest.h"


BTestSuite*
getTestSuite()
{
	BTestSuite* suite = new BTestSuite("ServicesKitCookies");
	CookieTest::AddTests(*suite);
	return suite;
}
