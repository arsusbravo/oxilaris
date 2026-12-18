<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        if (app()->isProduction()) {
            throw new \RuntimeException('Seeders are disabled in production to protect live data.');
        }

        $this->call([
            AdminUserSeeder::class,
        ]);
    }
}
