<?php

namespace App\Providers;

use Illuminate\Database\Console\Seeds\SeedCommand;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        Schema::defaultStringLength(191);

        // Protect live data: in production, block migrate:fresh, migrate:refresh,
        // migrate:reset, migrate:rollback, db:wipe and db:seed.
        $isProduction = $this->app->isProduction();
        DB::prohibitDestructiveCommands($isProduction);
        SeedCommand::prohibit($isProduction);
    }
}
