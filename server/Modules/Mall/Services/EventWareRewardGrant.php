<?php

declare(strict_types=1);

namespace Modules\Mall\Services;

use App\Services\Rewards\GrantOrigin;
use App\Services\Rewards\GrantOutcome;
use App\Services\Rewards\RevokeOutcome;
use App\Services\Rewards\RewardGranter;
use App\Services\Rewards\RewardSpec;
use App\Services\Rewards\SkipReason;

/**
 * The older RewardGrant port of the 'event_ware' kind, for the CP couple prizes. Every answer is the one of {@see
 * EventWareKind}.
 */
final class EventWareRewardGrant implements RewardGranter
{
    public function type(): string
    {
        return 'event_ware';
    }

    public function check(RewardSpec $spec): ?SkipReason
    {
        return (new EventWareKind())->check($spec);
    }

    public function grant(int $userId, RewardSpec $spec, GrantOrigin $origin): GrantOutcome
    {
        return (new EventWareKind())->grant($userId, $spec, $origin);
    }

    public function revoke(int $userId, int|string|null $target, GrantOrigin $origin): RevokeOutcome
    {
        return (new EventWareKind())->revoke($userId, $target, $origin);
    }

    public function labels(array $targets): array
    {
        return (new EventWareKind())->labels($targets);
    }
}
