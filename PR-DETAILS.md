## Summary

This PR introduces two smart contracts that forecast the inevitable transition from Sunday meal prep containers to Thursday takeout orders using blockchain-based behavioral analytics.

## Changes

### Contracts Added

**1. Tupperware Archaeology Module (`tupperware-archaeology-module.clar`)**
- 368 lines of Clarity code
- Tracks container lifecycle from fresh to expired
- Implements bio-signature evolution tracking
- Records inspection events and disposal history
- Provides expiration prediction functionality

**2. Pan Cleaning Avoidance Index (`pan-cleaning-avoidance-index.clar`)**
- 407 lines of Clarity code
- Calculates global avoidance index based on cleaning difficulty
- Tracks user avoidance scores and takeout patterns
- Predicts takeout likelihood with recommendation system
- Monitors task completion and difficulty metrics

## Technical Details

### Tupperware Archaeology Module Features
- **Container Registration**: Record meal prep containers with descriptions
- **Bio-Signature Tracking**: Generate and evolve cryptographic signatures over time
- **Freshness Scoring**: Dynamic scoring based on age (100 = fresh, 10 = expired)
- **Status Management**: Five status levels (fresh, aging, questionable, expired, discarded)
- **Event History**: Complete audit trail of inspections and status changes
- **Expiration Prediction**: Calculate blocks until expiration threshold

### Pan Cleaning Avoidance Index Features
- **Difficulty Classification**: Five difficulty levels (easy to nope)
- **Weighted Scoring**: Difficulty-based scoring system
- **Global Index**: Aggregate avoidance metrics across all users
- **Takeout Probability**: Calculated recommendations based on avoidance score
- **Task Completion**: Track when users overcome cleaning challenges
- **Daily Snapshots**: Historical index tracking with spike prediction

## Data Structures

### Key Maps
- Container tracking with owner and timestamp data
- User-specific container and task lists
- Bio-signature evolution snapshots
- Cleaning task records with difficulty scores
- User avoidance scores and takeout history

## Validation

- All contracts pass `clarinet check` ✓
- 368 lines in tupperware-archaeology-module.clar ✓
- 407 lines in pan-cleaning-avoidance-index.clar ✓
- Clean Clarity syntax with proper error handling ✓
- No cross-contract calls or trait usage ✓

## Use Cases

1. **Meal Planning Analytics**: Track actual usage of prepared meals
2. **Behavioral Prediction**: Forecast when users will opt for takeout
3. **Budget Planning**: Correlate cleaning difficulty with food spending
4. **Habit Formation**: Monitor patterns in cooking vs. ordering
5. **Waste Reduction**: Better understand food storage timeframes

## Testing

Contract syntax validated with Clarinet. Test files generated for both contracts:
- `tests/tupperware-archaeology-module.test.ts`
- `tests/pan-cleaning-avoidance-index.test.ts`

## Notes

- Freshness thresholds calibrated for ~1, 3, and 7 day periods
- Bio-signatures use keccak256 for deterministic evolution tracking
- Avoidance scores capped at 100 to prevent overflow
- All user data isolated with principal-based access control
