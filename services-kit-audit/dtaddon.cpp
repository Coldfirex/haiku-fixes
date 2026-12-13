// Test add-on with only the Services Kit DataTest
// (src/tests/kits/net/service), for build-ck.sh.
#include <TestSuite.h>
#include <TestSuiteAddon.h>

#include "DataTest.h"


BTestSuite*
getTestSuite()
{
	BTestSuite* suite = new BTestSuite("ServicesKitData");
	DataTest::AddTests(*suite);
	return suite;
}
