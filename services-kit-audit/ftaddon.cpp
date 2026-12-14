// Test add-on with only the Services Kit FileTest
// (src/tests/kits/net/service), for build-ft.sh.
#include <TestSuite.h>
#include <TestSuiteAddon.h>

#include "FileTest.h"


BTestSuite*
getTestSuite()
{
	BTestSuite* suite = new BTestSuite("ServicesKitFile");
	ServiceFileTest::AddTests(*suite);
	return suite;
}
