<?php

namespace Modules\Mall\Exceptions;

use RuntimeException;

/**
 * The pack changed between the decision of a purchase and its transaction (it was used, it ran out, a parallel
 * purchase replaced it). The purchase is rolled back whole, coins included, and the user is told to try again.
 */
class PackChangedDuringPurchaseException extends RuntimeException
{
}
