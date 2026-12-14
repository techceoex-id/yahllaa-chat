<?php

namespace Modules\Mall\Exceptions;

use DomainException;

/**
 * The couple-slots card cannot hold more than SeatsCard::MAX_SEATS. A purchase that would pass it is refused before
 * the payment.
 */
class SeatsOverMaximumException extends DomainException
{
}
